local M={}
M.header='PhotoID,PhotoUUID,BatchID,IssueKey,Category,Reason,ProposedKeyword,IncorrectKeyword'
M.fields={'key','category','reason','proposed','incorrect','status','firstBatch','lastBatch','decisionDate','resolutionEvidence'}
M.resolutionHeader='PhotoID,PhotoUUID,BatchID,IssueKey,ResolutionType,ConfirmedKeyword,Evidence'
local function encode(s)
    return (s:gsub('[%%\t\r\n]',function(c) return string.format('%%%02X',string.byte(c)) end))
end
local function decode(s)
    return (s:gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end))
end
function M.pack(records)
    local rows={}
    for _,r in ipairs(records) do
        local cols={}
        for i,k in ipairs(M.fields) do cols[i]=encode(r[k] or '') end
        rows[#rows+1]=table.concat(cols,'\t')
    end
    return table.concat(rows,'\n')
end
function M.unpack(s)
    local records,seen={},{}
    for line in s:gmatch('[^\n]+') do
        local cols={}
        for v in (line..'\t'):gmatch('(.-)\t') do cols[#cols+1]=decode(v) end
        assert(#cols==9 or #cols==#M.fields,'Invalid stored review record')
        local r={}
        for i,k in ipairs(M.fields) do r[k]=cols[i] or '' end
        assert(r.key~='' and not seen[r.key],'Duplicate stored review issue')
        assert(r.status=='Open' or r.status=='Approved' or r.status=='Declined' or r.status=='Resolved' or r.status=='Auto resolved','Invalid review decision')
        seen[r.key]=true
        records[#records+1]=r
    end
    return records
end
function M.read(p)
    return p:getPropertyForPlugin(_PLUGIN,'reviewIssueLedger') or ''
end
-- Preserve old multi-line summaries as a single unresolved group. Never infer
-- how independent legacy categories, reasons and proposed paths correspond.
function M.legacy(key,category,reason,proposed,batch)
    return {key=key,category=category,reason=reason,proposed=proposed,incorrect='',
        status='Open',firstBatch=batch,lastBatch=batch,decisionDate=''}
end
function M.load(p,saved)
    local records=M.unpack(M.read(p))
    if #records==0 and saved.reviewStatus=='Review required' then
        records[1]=M.legacy('legacy-existing',saved.reviewCategories,saved.reviewReasons,saved.proposedKeywords,saved.classifiedBatch)
    end
    return records
end
function M.merge(records,incoming,batch)
    local added,suppressed=0,0
    local existing={}
    for _,r in ipairs(records) do existing[r.key]=r end
    for _,r in ipairs(incoming) do
        local old=existing[r.key]
        -- Older results have no stable keys; deduplicate exact legacy groups.
        if r.key:match('^legacy%-incoming:') then
            for _,candidate in ipairs(records) do
                if candidate.category==r.category and candidate.reason==r.reason and candidate.proposed==r.proposed and candidate.incorrect==r.incorrect then old=candidate; break end
            end
        end
        if old then
            assert(old.category==r.category and old.proposed==r.proposed and old.incorrect==r.incorrect,'Review issue key reused for a different issue')
            if old.status=='Open' or old.status=='Auto resolved' then
                old.status='Open'; old.decisionDate=''
                old.reason=r.reason
                old.lastBatch=batch
            else suppressed=suppressed+1 end
        else
            r.firstBatch=batch; r.lastBatch=batch; r.status='Open'; r.decisionDate=''
            records[#records+1]=r; existing[r.key]=r; added=added+1
        end
    end
    return records,added,suppressed
end
-- Only explicit evidence-backed resolutions; silence is never resolution.
function M.reconcile(records, resolutions, incomingKeys, present, batch, date, genreCorrections)
    local count=0
    local byKey={}
    for _,r in ipairs(records) do byKey[r.key]=r end
    for _,c in ipairs(resolutions) do
        local r=assert(byKey[c.IssueKey],'Unknown issue to resolve')
        assert(r.status=='Open' and not incomingKeys[r.key],'Only existing open issues may be automatically resolved')
        assert(not r.key:match('^legacy%-') or (not r.category:find('[\r\n]') and not r.proposed:find('[\r\n]') and not r.reason:find('[\r\n]')),'Grouped legacy issue requires manual review')
        assert(present[c.ConfirmedKeyword],'Confirmed keyword must be directly assigned after import')
        if c.ResolutionType=='Keyword satisfied' then
            assert(r.proposed~='' and r.proposed==c.ConfirmedKeyword,'Resolution must satisfy the original keyword proposal')
            assert(r.incorrect=='' or not present[r.incorrect],'Incorrect keyword is still assigned')
        elseif c.ResolutionType=='Identification confirmed' then
            assert(r.category=='Species identification' or r.category=='Subject identification','Identification resolution requires identification issue')
            assert(r.proposed=='' or r.proposed==c.ConfirmedKeyword,'Confirmation differs from proposal')
            assert(r.incorrect=='' or not present[r.incorrect],'Incorrect keyword is still assigned')
        elseif c.ResolutionType=='Genre corrected' then
            assert(r.category=='Metadata conflict','Genre closure requires metadata conflict issue')
            assert(r.proposed=='' or r.proposed==c.ConfirmedKeyword,'Genre confirmation differs from proposal')
            local matched=false
            for old,new in pairs(genreCorrections or {}) do
                if new==c.ConfirmedKeyword and not present[old] and (r.incorrect=='' or r.incorrect==old) then matched=true end
            end
            assert(matched,'Genre resolution requires a validated genre replacement in this import')
        else error('Unsupported automatic resolution type') end
        r.status='Auto resolved'
        r.lastBatch=batch
        r.decisionDate=date
        local event=date..' | '..batch..' | '..c.ResolutionType..': '..c.ConfirmedKeyword..'\n'..c.Evidence
        r.resolutionEvidence=(r.resolutionEvidence and r.resolutionEvidence~='' and r.resolutionEvidence..'\n\n' or '')..event
        count=count+1
    end
    return count
end
-- Only the exact, single-field legacy placeholder warning is eligible.
function M.placeholderField(r)
    if r.status~='Open' or r.category~='Metadata conflict' or r.proposed~='' or r.incorrect~='' then return nil end
    local reason=r.reason:lower()
    if reason:find('[\r\n]') then return nil end
    for _,field in ipairs({'caption','title'}) do
        if reason=='existing '..field..' is the literal placeholder default; current importer preserves non-empty '..field..'s.' then return field end
    end
end
function M.isRealText(field,value)
    local t=(value or ''):match('^%s*(.-)%s*$'):lower()
    return t~='' and t~='default' and t~='olympus digital camera' and t~=field
end
function M.closePlaceholders(records,text,date,batch)
    local count=0
    for _,r in ipairs(records) do
        local field=M.placeholderField(r)
        if field and M.isRealText(field,text[field]) then
            r.status='Auto resolved'
            r.decisionDate=date
            if batch then r.lastBatch=batch end
            local event=date..' | Placeholder no longer present in '..field..': '..text[field]
            r.resolutionEvidence=(r.resolutionEvidence and r.resolutionEvidence~='' and r.resolutionEvidence..'\n\n' or '')..event
            count=count+1
        end
    end
    return count
end
-- Narrow migration of the known historical domestic-cattle warning.
function M.closeObsoleteGenres(records,present,date,batch)
    local correct='~PHOTOGRAPHY|~Genre|domestic animal photography'
    local legacy='~PHOTOGRAPHY|~Genre|wildlife photography'
    local wildlife='~PHOTOGRAPHY|~Genre|nature photography|wildlife photography'
    if not present[correct] or present[legacy] or present[wildlife] then return 0 end
    local count=0
    for _,r in ipairs(records) do
        if r.status=='Open' and r.category=='Classification' and r.proposed=='' and r.incorrect=='' and
            r.reason=='Domestic cattle are not wildlife. Domestic animal photography exists in the exported hierarchy but is not yet in the approved plugin genre list; landscape genre added for this composition.' then
            r.status='Auto resolved'
            r.decisionDate=date
            if batch then r.lastBatch=batch end
            local event=date..' | Domestic animal genre assigned; both wildlife genre assignments absent.'
            r.resolutionEvidence=(r.resolutionEvidence and r.resolutionEvidence~='' and r.resolutionEvidence..'\n\n' or '')..event
            count=count+1
        end
    end
    return count
end
-- Lightroom searchable strings must be strictly shorter than 512 bytes.
-- The non-searchable ledger is authoritative; these are display/search summaries.
local MAX_SEARCH_BYTES=511
local function boundedSummary(value)
    if #value<=MAX_SEARCH_BYTES then return value end
    local suffix='\n[More in Resolve Review Issues]'
    local n=MAX_SEARCH_BYTES-#suffix
    -- If the next byte is a UTF-8 continuation, back up to the codepoint boundary.
    while n>0 do
        local b=value:byte(n+1)
        if not b or b<128 or b>=192 then break end
        n=n-1
    end
    return value:sub(1,n)..suffix
end
local function boundedCategories(value)
    if #value<=MAX_SEARCH_BYTES then return value end
    -- Preserve every category token used by the current Review Smart Collections,
    -- even when a long legacy group or repeated categories precede it.
    local priority={}
    for _,token in ipairs({'Metadata conflict','Species','Subject identification'}) do
        if value:find(token,1,true) then priority[#priority+1]=token end
    end
    local seen,unique={},{}
    for line in value:gmatch('[^\r\n]+') do
        if not seen[line] then seen[line]=true; unique[#unique+1]=line end
    end
    local compact=table.concat(unique,'\n')
    if #compact<=MAX_SEARCH_BYTES then return compact end
    local prefix=table.concat(priority,'\n')
    return boundedSummary((prefix~='' and prefix..'\n' or '')..compact)
end
function M.summary(records)
    local categories,reasons,proposed={}, {}, {}
    local seen={}
    local open=0
    for _,r in ipairs(records) do
        if r.status=='Open' then
            open=open+1
            categories[#categories+1]=r.category
            reasons[#reasons+1]=r.reason
            if r.proposed~='' and not seen[r.proposed] then
                proposed[#proposed+1]=r.proposed; seen[r.proposed]=true
            end
        end
    end
    return {reviewStatus=open>0 and 'Review required' or 'Complete',
        reviewCategories=boundedCategories(table.concat(categories,'\n')),reviewReasons=boundedSummary(table.concat(reasons,'\n')),
        proposedKeywords=boundedSummary(table.concat(proposed,'\n')),open=open}
end
function M.write(p,records)
    local summary=M.summary(records)
    p:setPropertyForPlugin(_PLUGIN,'reviewIssueLedger',M.pack(records))
    for _,k in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
        p:setPropertyForPlugin(_PLUGIN,k,summary[k])
    end
end
function M.resolveAll(records,status,date)
    assert(status=='Approved' or status=='Declined' or status=='Resolved','Invalid resolution')
    for _,r in ipairs(records) do
        if r.status=='Open' then r.status=status; r.decisionDate=date end
    end
    return records
end
return M
