-- All catalogue-specific data belongs in the private release, never in source control.
local M={}
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local gps=mod('GeoQualityPolicy')
local geo=mod('GeoQuality')
local ready=mod('QualityEligibility').ready
local issues=mod('ReviewIssues')
local function prop(p,k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
local function where(path)
    return type(path)=='string' and path:match('^~WHERE|[^|]+') and not path:find('[%c]') and not path:find('||',1,true) and not path:match('|$')
end
function M.validate(r)
    assert(r.id and r.file and r.iso and r.batch and where(r.path),'Incomplete photograph reference')
    assert(r.mode=='fill' or r.mode=='repair' or r.mode=='correct' or r.mode=='move' or r.mode=='review','Invalid action')
    if r.mode=='review' then
        assert(not r.gps and not r.target and r.key and where(r.add) and where(r.remove) and r.reason,'Invalid review')
    else
        if r.mode=='move' or (r.mode=='correct' and r.target) then assert(where(r.target) and r.path~=r.target,'Invalid keyword move')
        else assert(not r.target and r.gps,'GPS only') end
        if r.gps then assert(gps.coordinate(gps.decode(r.gps))==r.gps and r.gps~='0.000000,0.000000','Invalid coordinate') end
        if r.mode=='repair' or r.mode=='correct' then assert(r.gps and gps.decode(r.old) and r.old~=r.gps,'Invalid repair')
        else assert(r.old=='','Existing GPS protected') end
    end
end
local function direct(p)
    local w={}
    for k in pairs(geo.paths(p)) do if k:match('^~WHERE|') then w[#w+1]=k end end
    table.sort(w)
    return gps.deepest(geo.paths(p)),table.concat(w,'\n')
end
function M.check(p,r)
    if not p or tostring(p.localIdentifier)~=r.id or p:getFormattedMetadata('fileName')~=r.file or
       tostring(p:getRawMetadata('dateTimeOriginalISO8601') or '')~=r.iso or prop(p,'classifiedBatch')~=r.batch then return nil,'Identity or batch changed' end
    if not ready(p) then return nil,'No longer a picked green still' end
    local path,assigned=direct(p)
    if not path or path~=r.path or assigned~=(r.assigned or r.path) then return nil,'Location changed or ambiguous' end
    local native=p:getRawMetadata('gps')
    if (native~=nil and gps.coordinate(native)~=r.old) or (native==nil and r.old~='') then return nil,'GPS changed or already applied' end
    if r.state and prop(p,'reviewStatus')~=r.state or r.gpsState and prop(p,'gpsStatus')~=r.gpsState then return nil,'Status changed' end
    if r.mode=='review' then
        if prop(p,'reviewStatus')~='Review required' or not (path==r.add or path:sub(1,#r.add+1)==r.add..'|')
            or path==r.remove or path:sub(1,#r.remove+1)==r.remove..'|' then return nil,'Review no longer matches' end
        local ok,records=pcall(issues.unpack,issues.read(p))
        if ok then for _,i in ipairs(records) do
            if i.status=='Open' and i.key==r.key and i.incorrect==r.remove and i.proposed==r.add and i.reason==r.reason then
                i.status='Resolved';i.decisionDate=os.date('%Y-%m-%d')
                i.resolutionEvidence='User confirmed existing location assignment: '..path
                return records
            end
        end end
        return nil,'Issue absent or changed'
    end
    if prop(p,'gpsAssigned')~='' or prop(p,'gpsStatus')=='Manually adjusted' then return nil,'Protected GPS history' end
    return true
end
-- The recovery index deliberately contains assignable paths only. The root
-- is needed for traversal, never as an assignment or a recovery target.
function M.moveIndex(cat)
    local index=mod('RecoveryJournal').keywordIndex(cat)
    for _,k in ipairs(cat:getKeywords()) do
        if k:getName()=='~WHERE' then
            assert(not index['~WHERE'],'Multiple ~WHERE roots. No location changes made.')
            assert(k:getAttributes().keywordType~='person','Person keyword protected')
            index['~WHERE']=k
        end
    end
    assert(index['~WHERE'],'Cannot find the existing ~WHERE root. No location changes made.')
    return index
end
function M.preflight(index,r)
    assert(index[r.path],'Missing original location: '..r.path)
    local path=''
    for part in r.target:gmatch('[^|]+') do
        path=path=='' and part or path..'|'..part
        assert(index[path] or part:sub(1,1)~='~','Missing protected location group: '..path)
    end
end
-- Create missing definitions in parent-first order. Never use a newly
-- returned SDK object until Lightroom has committed and we have reindexed.
function M.missing(index,work)
    local seen,paths={},{}
    for _,r in ipairs(work) do
        M.preflight(index,r)
        local path=''
        for part in r.target:gmatch('[^|]+') do
            path=path=='' and part or path..'|'..part
            if not index[path] and not seen[path] then
                paths[#paths+1]=path
                seen[path]=true
            end
        end
    end
    return paths
end
function M.stage(cat,paths,guard,stage)
    local layout=mod('CollectionLayout')
    for _,path in ipairs(paths) do
        stage('Creating '..path)
        layout.gate(cat,'Create location keyword',function()
            guard()
            local live=M.moveIndex(cat)
            assert(not live[path],'Location appeared after preview: '..path)
            local prefix,name=path:match('^(.*)|([^|]+)$')
            local parent=assert(live[prefix],'Missing parent: '..prefix)
            assert(name:sub(1,1)~='~' and (prefix=='~WHERE' or prefix:match('^~WHERE|')) and parent:getAttributes().keywordType~='person','Protected location')
            for _,k in ipairs(parent:getChildren()) do
                assert(k:getName():lower()~=name:lower(),'Conflicting location: '..path)
            end
            assert(cat:createKeyword(name,{},true,parent,false),'Cannot create '..path)
        end)
        stage('Checking new keyword '..path)
        assert(M.moveIndex(cat)[path],'New keyword unavailable after creation: '..path)
    end
end
function M.write(p,r,index,cat,stage)
    stage=stage or function()end
    local records,why=M.check(p,r)
    assert(records,why)
    if r.mode=='review' then
        stage('Saving location review')
        local expected={ledger=issues.pack(records),summary=issues.summary(records)}
        issues.write(p,records)
        return expected
    end
    if r.target then
        local parent=assert(index[r.target],'Location unavailable: '..r.target)
        stage('Adding '..r.target)
        assert(p:addKeyword(parent)~=false,'Location addition refused')
        stage('Removing '..r.path)
        assert(p:removeKeyword(assert(index[r.path]))~=false,'Location removal refused')
    end
    if r.gps then
        stage('Writing GPS')
        p:setRawMetadata('gps',gps.decode(r.gps))
        p:setPropertyForPlugin(_PLUGIN,'gpsAssigned',r.gps)
        p:setPropertyForPlugin(_PLUGIN,'gpsStatus','Approximate GPS')
        p:setPropertyForPlugin(_PLUGIN,'gpsEvidence',r.label..' / '..r.source)
    elseif r.target then
        stage('Updating keyword-only location evidence')
        local path=r.target
        local ref=geo.references(cat)[path]
        local status=gps.status(nil,'','',path,false,ref)
        p:setPropertyForPlugin(_PLUGIN,'gpsStatus',status)
        p:setPropertyForPlugin(_PLUGIN,'gpsEvidence',path..(ref and ref.source and ' / '..ref.source or ''))
    end
end
function M.observed(p)
    if not p then return 'Unavailable','','','' end
    local raw=p:getRawMetadata('gps')
    return gps.coordinate(raw) or (raw~=nil and 'Invalid' or ''),prop(p,'gpsAssigned'),prop(p,'gpsStatus'),prop(p,'gpsEvidence')
end
-- Only run after the catalogue write has returned.
function M.verifyReview(p,r,expected)
    if r.mode~='review' then return end
    local prefix='Photo '..r.id..' after write: '
    assert(expected and issues.read(p)==expected.ledger,prefix..'stored review record differs from expected decision')
    for _,key in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
        assert(prop(p,key)==expected.summary[key],prefix..key..' does not match remaining open issues')
    end
end
function M.verifyMove(p,r)
    if not r.target then return end
    local paths=geo.paths(p)
    assert(paths[r.target] and not paths[r.path] and direct(p)==r.target,
        'Location verification failed after write for photo '..r.id)
    if not r.gps then assert(p:getRawMetadata('gps')==nil,'Unexpected GPS change for photo '..r.id) end
end
function M.verifyGPS(p,r)
    if not r.gps then return end
    local actual,assigned,status,evidence=M.observed(p)
    local prefix='Photo '..r.id..' after write: '
    assert(actual==r.gps,prefix..'expected GPS '..r.gps..', found '..(actual=='' and 'empty' or actual))
    assert(assigned==r.gps,prefix..'GPS reference mismatch: '..assigned)
    assert(status=='Approximate GPS',prefix..'GPS status mismatch: '..status)
    assert(evidence==r.label..' / '..r.source,prefix..'GPS evidence mismatch')
end
return M
