local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local UUID=import 'LrUUID'
local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
local M={}
local function quote(s) return "'"..s:gsub("'", "'\\''").."'" end
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
local function str(v) return v==nil and '' or tostring(v) end
local function pathOf(k)
    local p=k:getParent()
    return p and pathOf(p)..'|'..k:getName() or k:getName()
end
local function managed(k,path)
    if k:getAttributes().keywordType=='person' then return false end
    local root=path:match('^[^|]+')
    if not ({['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true,['~REVIEW']=true})[root] then return false end
    for part in path:gmatch('[^|]+') do
        if part=='~WHO' or part=='~Pets' or part=='~Relationship' or (root=='~WHAT' and part=='~Occasion') then return false end
    end
    return true
end
function M.run(catalog,dir,resultDir,batch,plan,status,detail,context)
    local stage=Paths.child(dir,'verification-stage-'..UUID.generateUUID())
    assert(Files.createAllDirectories(stage))
    context:addCleanupHandler(function() Files.delete(stage) end)
    local names={}
    local function open(name,header)
        names[#names+1]=name
        local f=assert(io.open(Paths.child(stage,name),'wb'))
        context:addCleanupHandler(function() pcall(function() f:close() end) end)
        row(f,header)
        return f
    end
    local function copy(source,name,dest)
        local p=Paths.child(source,name)
        if Files.exists(p)=='file' then
            assert(Files.copy(p,Paths.child(stage,dest)))
            names[#names+1]=dest
        end
    end
    for _,n in ipairs({'manifest.csv','metadata.csv','keywords.csv','assignments.csv','review-context.csv','classification-state.csv','assessment-state.csv','review-state.csv','intent-state.csv','location-state.csv','colour-state.csv','geo-candidates.csv'}) do copy(dir,n,'before-'..n) end
    for _,n in ipairs({'results.csv','result-keywords.csv','result-removals.csv','result-assessments.csv','result-text-corrections.csv','result-review-issues.csv','result-review-resolutions.csv','result-auto-attributes.csv','result-dynamic-keywords.csv','result-intent.csv','result-locations.csv','result-colours.csv'}) do copy(resultDir,n,'requested-'..n) end
    local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
    local version=string.format('%d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
    local manifest=open('verification-manifest.csv',{'Key','Value'})
    for _,r in ipairs({{'SchemaVersion','1'},{'BatchID',batch},{'PluginVersion',version},{'Outcome',status},{'Detail',str(detail)},{'ReadbackTime',os.date('!%Y-%m-%dT%H:%M:%SZ')},{'PhotoCount',#plan}}) do row(manifest,r) end
    local fields={'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','reviewIssueLedger','classifiedBatch','batchHistory','aiEnrichmentVersion','photographicIntent','photographicIntentSource','aiIntent','aiIntentEvidence','intentOverride','imageColour','backgroundColour','secondaryColour'}
    local header={'PhotoID','PhotoUUID','Title','Caption','Rating','Pick','ColourLabel','Latitude','Longitude','Country','State','City','Sublocation'}
    for _,k in ipairs(fields) do header[#header+1]=k end
    for _,k in ipairs(assessment.guidedFields) do header[#header+1]=k end
    local actual=open('actual-metadata.csv',header)
    local assignments=open('actual-assignments.csv',{'PhotoID','KeywordPath','KeywordID'})
    local expected=open('expected-changes.csv',{'PhotoID','Operation','KeywordPath','Evidence'})
    local protected=open('protected-keyword-counts.csv',{'PhotoID','Count'})
    local hierarchy=open('actual-keywords.csv',{'KeywordPath','KeywordID','IncludeOnExport','Synonyms'})
    local members=open('actual-collections.csv',{'CollectionPath','PhotoID'})
    local targets={}
    for _,e in ipairs(plan) do targets[tostring(e.photo.localIdentifier)]=e end
    local function walk(k)
        local p=pathOf(k)
        if not managed(k,p) then return end
        row(hierarchy,{p,str(k.localIdentifier),str(k:getAttributes().includeOnExport),table.concat(k:getSynonyms() or {},'|')})
        for _,child in ipairs(k:getChildren()) do walk(child) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k) end
    for _,e in ipairs(plan) do
        local p=e.photo
        local id=tostring(p.localIdentifier)
        local gps=p:getRawMetadata('gps') or {}
        local vals={id,str(p:getRawMetadata('uuid')),str(p:getFormattedMetadata('title')),str(p:getFormattedMetadata('caption')),str(p:getRawMetadata('rating')),str(p:getRawMetadata('pickStatus')),str(p:getRawMetadata('colorNameForLabel')),str(gps.latitude),str(gps.longitude),str(p:getFormattedMetadata('country')),str(p:getFormattedMetadata('stateProvince')),str(p:getFormattedMetadata('city')),str(p:getFormattedMetadata('location'))}
        for _,k in ipairs(fields) do vals[#vals+1]=str(p:getPropertyForPlugin(_PLUGIN,k)) end
        local a=assessment.read(p,true)
        for _,k in ipairs(assessment.guidedFields) do vals[#vals+1]=str(a[k]) end
        row(actual,vals)
        local count=0
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            local path=pathOf(k)
            if managed(k,path) then row(assignments,{id,path,str(k.localIdentifier)}) else count=count+1 end
        end
        row(protected,{id,count})
        for _,k in ipairs(e.keys) do row(expected,{id,'Add',pathOf(k),''}) end
        for _,c in ipairs(e.corrections) do row(expected,{id,'Remove',c.path,c.reason}) end
        for path,a in pairs(e.autoPaths or {}) do row(expected,{id,'Add',path,a.evidence}) end
    end
    local function collections(parent,prefix)
        for _,c in ipairs(parent:getChildCollections()) do
            for _,p in ipairs(c:getPhotos()) do
                local id=tostring(p.localIdentifier)
                if targets[id] then row(members,{prefix..c:getName(),id}) end
            end
        end
        for _,s in ipairs(parent:getChildCollectionSets()) do collections(s,prefix..s:getName()..' / ') end
    end
    for _,s in ipairs(catalog:getChildCollectionSets()) do
        local n=s:getName()
        if n=='Photographic Library' or n=='Photo Shoot Agent' or n=='Photo Shoot Agent - Testing' or n=='Workflow' or n=='AI Ratings' or n=='Shoot Classification Batches' or n=='Photo Shoot Agent - Genre Migration' then collections(s,n..' / ') end
    end
    for _,f in ipairs({manifest,actual,assignments,expected,protected,hierarchy,members}) do assert(f:close()) end
    local archive=Paths.child(dir,'ShootBatch-'..batch:sub(1,8)..'-verification-'..UUID.generateUUID():sub(1,8)..'.zip')
    local args={}
    for _,name in ipairs(names) do args[#args+1]=quote(name) end
    assert(Tasks.execute('cd '..quote(stage)..' && /usr/bin/zip -q '..quote(archive)..' '..table.concat(args,' '))==0,'Verification ZIP creation failed')
    assert(Tasks.execute('/usr/bin/unzip -tq '..quote(archive))==0,'Verification ZIP integrity failed')
    return archive
end
return M

