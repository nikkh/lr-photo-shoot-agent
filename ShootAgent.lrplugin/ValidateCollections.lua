local Files=import 'LrFileUtils'
local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local function mod(n) return dofile(Paths.child(_PLUGIN.path,n..'.lua')) end
local q=mod('QualityIndex')
local same=mod('IntentCollectionRules').same
-- Intersections and unions are insensitive to the display order of terms.
local function canonical(v)
    if type(v)~='table' then return type(v)..string.format('%q',tostring(v)) end
    local parts={}
    for k,x in pairs(v) do
        local unordered=type(k)=='number' and (v.combine=='intersect' or v.combine=='union')
        parts[#parts+1]=(unordered and '*' or canonical(k))..'='..canonical(x)
    end
    table.sort(parts)
    return '{'..table.concat(parts,',')..'}'
end
local expected=mod('ValidationRules')
local base='Photo Shoot Agent / 06 - Catalogue Health / '
local checks={
 {'Missing Subject','Subject'},
 {'Organisational Parent Assignments','Organisation','organisationparent'},
 {'Potentially Redundant Parent Assignments','Redundant','redundantparent'},
 {'Wildlife Identification Opportunities','Wildlife','identifybird','identifymammal','identifyinsect'},
 {'Botanical Identification Opportunities','Botanical','identifyplant','identifyfungus'}
}
local function tokens(s)
    local out={}
    for t in s:gmatch('%S+') do out[t]=true end
    return out
end
local function run(ctx)
    local dest=Dialogs.runOpenPanel{title='Save read-only collection validation',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
    if not dest then return end
    local cat=import('LrApplication').activeCatalog()
    local progress=import('LrProgressScope'){title='Validating smart collections',functionContext=ctx}
    progress:setCancelable(true)
    local function tick()
        if progress:isCanceled() then error('Cancelled. No completed report saved.') end
        Tasks.yield()
    end
    local found,member,status,tracked={},{},{},{}
    for _,d in ipairs(checks) do tracked[base..d[1]]=true end
    local function walk(parent,path)
        for _,c in ipairs(parent:getChildCollections()) do
            local key=path..c:getName()
            if expected[key] or c:isSmartCollection() then
                if found[key] then status[key]='Duplicate path'; member[key]=nil
                else
                    found[key]=true
                    if not c:isSmartCollection() then status[key]='Not smart'
                    elseif not expected[key] then status[key]='No reference rule'
                    else
                        local ok,rule=Tasks.pcall(function() return c:getSearchDescription() end)
                        status[key]=not ok and 'Rule unavailable' or canonical(rule)==canonical(expected[key]) and 'Match' or 'Definition differs'
                        if tracked[key] then
                            local success,list=Tasks.pcall(function() return c:getPhotos() end)
                            if success then
                                local set={}
                                for _,p in ipairs(list) do set[tostring(p.localIdentifier)]=true end
                                member[key]=set
                            else status[key]=status[key]..' / membership unavailable' end
                        end
                    end
                end
            end
        end
        tick()
        for _,s in ipairs(parent:getChildCollectionSets()) do walk(s,path..s:getName()..' / ') end
    end
    walk(cat,'')
    for key in pairs(expected) do status[key]=status[key] or 'Missing' end
    local index,ids=q.build(cat)
    assert(index['~WHAT'],'Subject hierarchy unavailable')
    local overrides=q.overrides(cat)
    local photos=cat:getAllPhotos()
    local file=Paths.child(dest[1],'CollectionValidation-'..os.date('%Y%m%d-%H%M%S')..'-'..import('LrUUID').generateUUID():sub(1,8)..'.csv')
    local tmp=file..'.partial'
    local f=assert(io.open(tmp,'wb'))
    ctx:addCleanupHandler(function() if f then f:close() end; if Files.exists(tmp) then Files.delete(tmp) end end)
    local header={'Record','PhotoID','Pick','Colour','Intent','StoredFlags','CalculatedFlags','FlagStatus','SubjectFindings','CollectionPath','RuleStatus'}
    for _,d in ipairs(checks) do for _,suffix in ipairs({'Expected','Actual','Reason'}) do header[#header+1]=d[2]..suffix end end
    local function write(row)
        local line={}
        for i=1,#header do
            local v=tostring(row[i] or '')
            if v:match('^[=+@%-]') and not tonumber(v) then v="'"..v end
            line[i]='"'..v:gsub('"','""')..'"'
        end
        assert(f:write(table.concat(line,',')..'\r\n'))
    end
    write(header)
    local keys={}
    for key in pairs(status) do keys[#keys+1]=key end
    table.sort(keys)
    local drift,unknown,diffs,flags,stills=0,0,0,0,0
    for _,key in ipairs(keys) do
        write({'Rule',[10]=key,[11]=status[key]})
        if expected[key] and status[key]~='Match' then drift=drift+1 end
        if tracked[key] and not member[key] then unknown=unknown+1 end
    end
    for i,p in ipairs(photos) do
        if i%50==1 then
            progress:setCaption('Checking '..i..' of '..#photos)
            progress:setPortionComplete(i-1,#photos)
            tick()
        end
        local id=tostring(p.localIdentifier)
        local video=p:getRawMetadata('isVideo')==true
        local pick=p:getRawMetadata('pickStatus')
        local colour=p:getRawMetadata('colorNameForLabel') or ''
        local intent=p:getPropertyForPlugin(_PLUGIN,'photographicIntent') or ''
        local stored=p:getPropertyForPlugin(_PLUGIN,'qualityParentFlags') or ''
        local fresh,details,rows='',nil,{}
        if not video then fresh,details,rows=q.compute(p,index,ids,overrides); stills=stills+1 end
        local t=tokens(fresh)
        local state=video and 'Skipped' or same(t,tokens(stored)) and 'Match' or stored=='' and 'Unset' or 'Different'
        if not video and state~='Match' then flags=flags+1 end
        local findings={}
        for _,r in ipairs(rows) do findings[#findings+1]=r.kind..' '..r.path end
        local row={video and 'Video' or 'Photo',id,pick or '',colour,intent,stored,fresh,state,table.concat(findings,' | '),'',''}
        for j,d in ipairs(checks) do
            local key=base..d[1]
            local reasons={}
            if video then reasons[1]='Video' else
                if pick~=1 then reasons[#reasons+1]='Not picked' end
                if colour~='green' then reasons[#reasons+1]='Not green' end
                if j>=4 and intent:lower()~='photographic work' then reasons[#reasons+1]='Outside Photographic Work' end
                if j==1 then
                    if next(q.direct(p,ids)) then reasons[#reasons+1]='Has eligible ~WHAT assignment' end
                else
                    local hit=false
                    for n=3,#d do if t[d[n]] then hit=true end end
                    if not hit then reasons[#reasons+1]='No qualifying calculated flag' end
                end
            end
            local want=#reasons==0 and 'Yes' or 'No'
            local actual=not member[key] and 'Unknown' or member[key][id] and 'Yes' or 'No'
            if want=='Yes' then reasons[1]='Eligible' end
            if actual=='Unknown' then reasons[#reasons+1]=status[key]
            elseif actual~=want then
                diffs=diffs+1
                reasons[#reasons+1]='Membership mismatch'
                if status[key]~='Match' then reasons[#reasons+1]=status[key] end
                if j>1 and state~='Match' then reasons[#reasons+1]='Flags '..state end
            end
            row[#row+1]=want; row[#row+1]=actual; row[#row+1]=table.concat(reasons,' / ')
        end
        write(row)
    end
    tick()
    assert(f:close()); f=nil
    assert(Files.move(tmp,file))
    progress:done()
    Dialogs.message('Collection validation saved',stills..' stills. '..flags..' unset or different flag records. '..diffs..' membership differences. '..unknown..' unavailable queues. '..drift..' reference rules need review. No catalogue changes.\n'..file,'info')
    import('LrShell').revealInShell(file)
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() import('LrFunctionContext').callWithContext('Validate collections',run) end)
    if not ok then Dialogs.message('Collection validation',tostring(err),'warning') end
end)
