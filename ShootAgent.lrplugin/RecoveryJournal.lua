local M={}
local Paths=import 'LrPathUtils'
local UUID=import 'LrUUID'
local Files=import 'LrFileUtils'
local fields={'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','reviewIssueLedger'}
local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
local extra={'aiEnrichmentVersion'}
local colour=dofile(Paths.child(_PLUGIN.path,'Colour.lua'))
local geo=dofile(Paths.child(_PLUGIN.path,'GeoQualityPolicy.lua'))
local geoFields={'gpsAssigned','gpsStatus','gpsEvidence'}
for _,k in ipairs(intent.fields) do extra[#extra+1]=k end
local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
local function enc(s)
    return (tostring(s or ''):gsub('[^%w_.%-]',function(c) return string.format('%%%02X',c:byte()) end))
end
local function dec(s) return (s:gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end)) end
local function pathOf(k)
    local parent=k:getParent()
    return parent and pathOf(parent)..'|'..k:getName() or k:getName()
end
local function allowed(k,path,legacy)
    if k:getAttributes().keywordType=='person' then return false end
    if not (path:match('^~WHAT|') or path:match('^~ATTRIBUTE|') or path:match('^~PHOTOGRAPHY|') or path:match('^~CONTEXT|') or (not legacy and path:match('^~WHERE|'))) then return false end
    for part in path:gmatch('[^|]+') do
        if part=='~WHO' or part=='~Pets' or part=='~Relationship' then return false end
    end
    return not path:match('^~WHAT|~Occasion|') and not path:match('^~WHAT|~Occasion$')
end
function M.capture(p,legacy,version)
    local r={id=tostring(p.localIdentifier),uuid=p:getRawMetadata('uuid'),
        title=p:getFormattedMetadata('title') or '',caption=p:getFormattedMetadata('caption') or '',
        rating=tostring(p:getRawMetadata('rating') or 0),batch=p:getPropertyForPlugin(_PLUGIN,'classifiedBatch') or '',
        history=p:getPropertyForPlugin(_PLUGIN,'batchHistory') or ''}
    assert(r.uuid and r.uuid~='','Missing photo UUID')
    if not legacy then
        r.schema=version or '4'
        if r.schema=='4' then
            r.gps=geo.coordinate(p:getRawMetadata('gps')) or ''
            for _,k in ipairs(geoFields) do r[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
        end
        if r.schema=='3' or r.schema=='4' then for _,k in ipairs(colour.fields) do r[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end end
        for _,k in ipairs(extra) do r[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
        for _,k in ipairs(location.fields) do r[k]=p:getFormattedMetadata(location.sdkKey(k)) or '' end
    end
    for _,field in ipairs(fields) do r[field]=p:getPropertyForPlugin(_PLUGIN,field) or '' end
    local a=assessment.read(p)
    for k,v in pairs(a) do r['assessment:'..k]=v end
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        local path=pathOf(k)
        if allowed(k,path,legacy) then
            assert(not r['keyword:'..path],'Duplicate keyword path')
            r['keyword:'..path]=tostring(k.localIdentifier)
        end
    end
    return r
end
local function pack(r)
    local keys,rows={},{}
    for k in pairs(r) do keys[#keys+1]=k end
    table.sort(keys)
    for _,k in ipairs(keys) do rows[#rows+1]=enc(k)..'='..enc(r[k]) end
    return table.concat(rows,'&')
end
local function unpackRow(s)
    local r={}
    for pair in s:gmatch('[^&]+') do
        local k,v=pair:match('^([^=]+)=(.*)$')
        assert(k and not r[dec(k)],'Malformed journal snapshot')
        r[dec(k)]=dec(v)
    end
    assert(r.id and r.uuid and r.title and r.caption and r.rating and r.batch and r.history,'Incomplete snapshot')
    for _,field in ipairs(fields) do assert(r[field]~=nil,'Incomplete review snapshot') end
    if r.schema then
        assert(r.schema=='2' or r.schema=='3' or r.schema=='4','Unsupported snapshot schema')
        if r.schema=='4' then assert(r.gps~=nil and (r.gps=='' or geo.decode(r.gps)),'Invalid GPS recovery field'); for _,k in ipairs(geoFields) do assert(r[k]~=nil,'Missing GPS provenance') end end
        if r.schema=='3' or r.schema=='4' then for _,k in ipairs(colour.fields) do assert(r[k]~=nil,'Missing recovery colour field') end end
        for _,k in ipairs(extra) do assert(r[k]~=nil,'Missing recovery field: '..k) end
        for _,k in ipairs(location.fields) do assert(r[k]~=nil,'Missing location field: '..k) end
    end
    return r
end
function M.same(a,b) return pack(a)==pack(b) end
function M.prepare(root,photos,operation)
    assert(Files.exists(root)=='directory','Recovery journal destination missing')
    local path=Paths.child(root,'Recovery-'..UUID.generateUUID()..'.journal')
    local f=assert(io.open(path,'wb'))
    assert(f:write('SHOOT-AGENT-RECOVERY-1\n'..enc(operation)..'\n'))
    local records={}
    for _,p in ipairs(photos) do
        local r=M.capture(p)
        records[#records+1]={photo=p,before=r}
        assert(f:write(pack(r)..'\n'))
    end
    assert(f:close())
    return {path=path,records=records}
end
function M.verifyBefore(journal)
    for _,e in ipairs(journal.records) do
        assert(M.same(M.capture(e.photo),e.before),'Metadata changed since recovery snapshot: '..e.before.id)
    end
end
function M.finish(journal)
    local f=assert(io.open(journal.path..'.after','wb'))
    for _,e in ipairs(journal.records) do assert(f:write(pack(M.capture(e.photo))..'\n')) end
    assert(f:close())
    local marker=assert(io.open(journal.path..'.applied','wb'))
    assert(marker:write('Verified operation\n')); assert(marker:close())
end
function M.load(path)
    assert(Files.exists(path..'.applied')=='file','Journal lacks verified completion marker')
    assert(not Files.exists(path..'.restored'),'Journal already restored')
    local f=assert(io.open(path,'rb'))
    assert(f:read('*l')=='SHOOT-AGENT-RECOVERY-1','Unsupported recovery journal')
    local operation=dec(assert(f:read('*l')))
    local before={}
    for line in f:lines() do before[#before+1]=unpackRow(line) end
    f:close()
    f=assert(io.open(path..'.after','rb'))
    local records,seen={},{}
    for line in f:lines() do
        local after=unpackRow(line)
        local b=assert(before[#records+1],'Unexpected after snapshot')
        assert(b.id==after.id and b.uuid==after.uuid and not seen[b.id],'Snapshot identity mismatch')
        seen[b.id]=true
        records[#records+1]={before=b,after=after}
    end
    f:close()
    assert(#records==#before and #records>0,'Incomplete recovery journal')
    return records,operation
end
function M.keywordIndex(catalog)
    local index={}
    local function walk(k)
        local path=pathOf(k)
        if allowed(k,path) then
            assert(not index[path],'Ambiguous keyword path: '..path)
            index[path]=k
        end
        for _,child in ipairs(k:getChildren()) do walk(child) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k) end
    return index
end
function M.plan(e,index)
    local changes={add={},remove={},text={},review={}}
    for key,id in pairs(e.before) do
        local path=key:match('^keyword:(.+)$')
        if path and e.after[key]~=id then
            assert(not e.after[key],'Keyword identity changed in journal')
            local k=assert(index[path],'Original keyword missing: '..path)
            assert(tostring(k.localIdentifier)==id,'Original keyword identity changed')
            changes.add[#changes.add+1]=k
        end
    end
    for key,id in pairs(e.after) do
        local path=key:match('^keyword:(.+)$')
        if path and not e.before[key] then
            local k=assert(index[path],'Replacement keyword missing: '..path)
            assert(tostring(k.localIdentifier)==id,'Replacement keyword identity changed')
            changes.remove[#changes.remove+1]=k
        end
    end
    for _,field in ipairs({'title','caption','rating'}) do
        if e.before[field]~=e.after[field] then changes.text[field]=e.before[field] end
    end
    for _,field in ipairs(fields) do
        if e.before[field]~=e.after[field] then changes.review[field]=e.before[field] end
    end
    if e.before.schema=='2' or e.before.schema=='3' or e.before.schema=='4' then
        assert(e.after.schema==e.before.schema,'Recovery schema mismatch')
        if e.before.schema=='4' then
            if e.before.gps~=e.after.gps then changes.text.gps=e.before.gps end
            for _,k in ipairs(geoFields) do if e.before[k]~=e.after[k] then changes.review[k]=e.before[k] end end
        end
        if e.before.schema=='3' or e.before.schema=='4' then for _,k in ipairs(colour.fields) do if e.before[k]~=e.after[k] then changes.review[k]=e.before[k] end end end
        for _,k in ipairs(extra) do
            if e.before[k]~=e.after[k] then changes.review[k]=e.before[k] end
        end
        for _,k in ipairs(location.fields) do
            if e.before[k]~=e.after[k] then changes.text[k]=e.before[k] end
        end
    end
    return changes
end
function M.apply(p,changes)
    for _,k in ipairs(changes.add) do p:addKeyword(k) end
    for _,k in ipairs(changes.remove) do p:removeKeyword(k) end
    for k,v in pairs(changes.text) do
        if k=='rating' then
            v=tonumber(v); assert(v and v>=0 and v<=5 and v==math.floor(v),'Invalid rating in journal')
        end
        if k=='gps' then
            if v=='' then p:setRawMetadata('gps',nil) else p:setRawMetadata('gps',assert(geo.decode(v),'Invalid recovery coordinates')) end
        else p:setRawMetadata(location.sdkKey(k),v) end
    end
    for k,v in pairs(changes.review) do p:setPropertyForPlugin(_PLUGIN,k,v) end
end
return M
