local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local M={}
local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
local fields={'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','classifiedBatch','reviewIssueLedger'}
local function read(p)
    local r={}
    for _,k in ipairs(fields) do r[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
    return r
end
local function same(a,b)
    for _,k in ipairs(fields) do if a[k]~=b[k] then return false end end
    return true
end
local function lines(s)
    local out={}
    for line in s:gmatch('[^\r\n]+') do
        if line:match('%S') then out[#out+1]=line end
    end
    return out
end
local function pathParts(path)
    assert(#path<=512 and not path:find('[\r\n%z]') and not path:find('||',1,true)
        and path:sub(1,1)~='|' and path:sub(-1)~='|','Invalid proposed path')
    local parts={}
    for part in path:gmatch('[^|]+') do parts[#parts+1]=part end
    assert(#parts>=3 and (parts[1]=='~WHAT' or parts[1]=='~ATTRIBUTE'),'Only subject/attribute proposals supported')
    for i=2,#parts do
        local name=parts[i]
        assert(name:match('%S') and name~='~WHO' and name~='~Pets' and name~='~Relationship'
            and name~='~Occasion','Protected path')
    end
    assert(parts[#parts]:sub(1,1)~='~','Cannot assign an organisational keyword')
    return parts
end
local function lookup(catalog,path)
    local parts=pathParts(path)
    local children=catalog:getKeywords()
    local parent
    for i,name in ipairs(parts) do
        local found
        for _,k in ipairs(children) do
            if k:getName():lower()==name:lower() then
                assert(not found and k:getName()==name,'Ambiguous or case-conflicting keyword: '..name)
                found=k
            end
        end
        if not found then
            assert(i==#parts,'Parent keyword does not exist: '..name)
            return nil,parent,name
        end
        assert(found:getAttributes().keywordType~='person','Protected person keyword')
        if i==#parts then return found,parent,name end
        parent=found
        children=found:getChildren()
    end
end
local function has(p,k)
    for _,v in ipairs(p:getRawMetadata('keywords') or {}) do
        if v.localIdentifier==k.localIdentifier then return true end
    end
    return false
end
local function writeGate(catalog,title,fn)
    local ran=false
    local result=catalog:withWriteAccessDo(title,function() fn(); ran=true end)
    assert(ran and (result=='executed' or result==nil),'Write gate did not execute')
end
function M.run(mode)
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            if mode=='queue' then
                local name='Photo Shoot Agent - Review Queue'
                local collection
                for _,c in ipairs(catalog:getChildCollections()) do
                    if c:getName()==name then collection=c; break end
                end
                if collection then
                    assert(collection:isSmartCollection(),'Existing collection has the queue name; rename it manually')
                else
                    if Dialogs.confirm(label..' — create review queue?',
                        'Create a Smart Collection for outstanding reviews. No photo metadata will change.',
                        'Create','Cancel')~='ok' then return end
                    writeGate(catalog,'Create Shoot Agent review queue',function()
                        collection=assert(catalog:createSmartCollection(name,{
                            combine='intersect',
                            {criteria='sdktext:com.nikkh.lr-photo-shoot-agent.reviewStatus',operation='all',value='Review required'}
                        },nil,false),'Unable to create queue')
                    end)
                end
                catalog:setActiveSources({collection})
                return
            end
            local selected=catalog:getTargetPhotos()
            assert(#selected>0,'Select photographs first')
            local records={}
            local shared
            for _,p in ipairs(selected) do
                local r=read(p)
                if r.reviewStatus=='Review required' then
                    if mode=='approve' or mode=='decline' then
                        local open={}
                        for _,issue in ipairs(issues.load(p,r)) do if issue.status=='Open' then open[#open+1]=issue end end
                        assert(#open==1 and open[1].incorrect=='','Replacement or multiple issues require individual review; no changes made.')
                        local proposals=lines(r.proposedKeywords)
                        local categories=lines(r.reviewCategories)
                        local reasons=lines(r.reviewReasons)
                        assert(#proposals==1 and #categories==1 and categories[1]=='New keyword' and #reasons==1,
                            'Selected review has multiple or ambiguous issues. Resolve manually; no changes made.')
                        assert(not shared or shared==proposals[1],'Select photographs sharing one proposed keyword')
                        shared=proposals[1]
                    end
                    records[#records+1]={photo=p,original=r,issues=issues.load(p,r)}
                end
            end
            if #records==0 then Dialogs.message(label,'No selected photos require review.','info'); return end
            assert(#records==#selected,'Select only photographs requiring review')
            local summary
            if mode=='approve' or mode=='decline' then
                pathParts(shared)
                if mode=='approve' then
                    local existing=lookup(catalog,shared)
                    summary=(existing and 'Apply existing keyword: ' or 'Create and apply keyword: ')..shared..
                        '\n\nPhotographs: '..#records..'\nResolve their single keyword review. Existing metadata retained.'
                else
                    summary='Decline proposal: '..shared..'\n\nPhotographs: '..#records..
                        '\nResolve their single keyword review without adding a keyword.'
                end
            elseif mode=='resolve' then
                -- Explicit acknowledgement of ALL outstanding issues, not an automatic correction.
                summary='Mark ALL outstanding review issues resolved for '..#records..' selected photographs.\n\n'..
                    'Only use after checking and manually correcting every issue in the Metadata panel. No keywords will be created or removed.'
            else error('Unknown review operation') end
            if Dialogs.confirm(label..' — '..mode..' review?',summary,'Confirm','Cancel')~='ok' then return end
            -- Lightroom cannot expose a new keyword's attributes or localIdentifier
            -- until the write transaction that created it has committed.
            if mode=='approve' and not lookup(catalog,shared) then
                writeGate(catalog,'Create approved Shoot Agent keyword',function()
                    for _,r in ipairs(records) do
                        assert(same(read(r.photo),r.original),'Review changed since confirmation')
                    end
                    local existing,parent,name=lookup(catalog,shared)
                    if not existing then
                        assert(catalog:createKeyword(name,{},true,parent,false),'Keyword creation failed')
                    end
                    -- Do not inspect or assign the returned keyword here.
                end)
            end
            local approved
            if mode=='approve' then
                approved=assert(lookup(catalog,shared),'Approved keyword missing after creation')
            end
            writeGate(catalog,'Resolve Shoot Agent review',function()
                for _,r in ipairs(records) do assert(same(read(r.photo),r.original),'Review changed since confirmation') end
                local k
                if mode=='approve' then
                    k=assert(lookup(catalog,shared),'Approved keyword no longer exists')
                    assert(k.localIdentifier==approved.localIdentifier,'Approved keyword changed since creation')
                end
                for _,r in ipairs(records) do
                    local p=r.photo
                    if k and not has(p,k) then p:addKeyword(k) end
                    local decision=mode=='approve' and 'Approved' or mode=='decline' and 'Declined' or 'Resolved'
                    issues.write(p,issues.resolveAll(r.issues,decision,os.date('%Y-%m-%d')))
                end
            end)
            local keyword
            if mode=='approve' then keyword=assert(lookup(catalog,shared),'Approved keyword missing after write') end
            for _,r in ipairs(records) do
                local now=read(r.photo)
                assert(now.reviewStatus=='Complete' and now.reviewCategories=='' and now.reviewReasons=='' and now.proposedKeywords=='' and
                    now.classifiedBatch==r.original.classifiedBatch,'Review verification failed')
                assert(issues.read(r.photo)==issues.pack(r.issues),'Review decision history verification failed')
                if keyword then assert(has(r.photo,keyword),'Keyword verification failed') end
            end
            Dialogs.message(label..' — review resolved','Verified '..#records..' photographs.','info')
        end)
        if not ok then Dialogs.message(label..' — review operation failed',tostring(err),'critical') end
    end)
end
return M
