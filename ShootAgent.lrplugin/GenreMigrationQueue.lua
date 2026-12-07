local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local mappings={
    {'Wildlife','~PHOTOGRAPHY|~Genre|wildlife photography'},
    {'Macro','~PHOTOGRAPHY|~Genre|macro photography'},
    {'Urban','~PHOTOGRAPHY|~Genre|urban photography'},
    {'Rural','~PHOTOGRAPHY|~Genre|rural photography'},
    {'Documentary under Food','~PHOTOGRAPHY|~Genre|food photography|documentary photography'},
}
local function scan(catalog,progress)
    local index=recovery.keywordIndex(catalog)
    local byId,groups={},{}
    for i,m in ipairs(mappings) do
        groups[i]={}
        local k=index[m[2]]
        if k then byId[k.localIdentifier]=i end
    end
    local photos=catalog:getAllPhotos()
    for i,p in ipairs(photos) do
        if progress then assert(not progress:isCanceled(),'Cancelled') end
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            local n=byId[k.localIdentifier]
            if n then groups[n][#groups[n]+1]=p end
        end
        if progress and i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    return groups
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Genre migration queues',function()
            Context.callWithContext('Genre migration queues',function(context)
                local catalog=App.activeCatalog()
                local progress=Progress{title='Finding legacy genre assignments',functionContext=context}
                progress:setCancelable(true)
                local groups=scan(catalog,progress)
                progress:done()
                local lines={}
                for i,m in ipairs(mappings) do lines[#lines+1]=m[1]..': '..#groups[i] end
                if Dialogs.confirm('Build genre migration queues?',table.concat(lines,'\n')..
                    '\n\nCreate or refresh five dedicated regular collections. No keyword assignments change. Run this command again after importing batches to refresh membership.','Build','Cancel')~='ok' then return end
                local function write(label,fn)
                    local ran=false
                    local result=catalog:withWriteAccessDo(label,function() fn(); ran=true end)
                    assert(ran and (result=='executed' or result==nil),'Queue write did not execute: '..label)
                end
                local name='Photo Shoot Agent - Genre Migration'
                local function findSet()
                    local found
                    for _,s in ipairs(catalog:getChildCollectionSets()) do
                        if s:getName()==name then
                            assert(not found,'Duplicate genre migration collection set')
                            found=s
                        end
                    end
                    return found
                end
                if not findSet() then
                    write('Create genre migration collection set',function()
                        assert(not findSet(),'Collection set appeared; retry')
                        assert(catalog:createCollectionSet(name,nil,false),'Cannot create migration collection set')
                    end)
                end
                -- SDK does not expose new collection information until commit.
                local set=assert(findSet(),'Migration collection set missing after commit')
                local function findCollections()
                    local found={}
                    for _,c in ipairs(set:getChildCollections()) do
                        local title=c:getName()
                        for i,m in ipairs(mappings) do
                            if title=='Legacy - '..m[1] then
                                assert(not found[i],'Duplicate migration collection: '..title)
                                assert(not c:isSmartCollection(),'Queue name conflicts with Smart Collection: '..title)
                                found[i]=c
                            end
                        end
                    end
                    return found
                end
                local existing=findCollections()
                local missing=false
                for i in ipairs(mappings) do if not existing[i] then missing=true end end
                if missing then
                    write('Create genre migration collections',function()
                        local live=findCollections()
                        for i,m in ipairs(mappings) do
                            if not live[i] then
                                assert(catalog:createCollection('Legacy - '..m[1],set,false),'Cannot create migration collection')
                            end
                        end
                    end)
                end
                local collections=findCollections()
                for i in ipairs(mappings) do assert(collections[i],'Migration collection missing after commit') end
                local first
                write('Populate genre migration queues',function()
                    local fresh=scan(catalog,nil)
                    for i in ipairs(mappings) do
                        local seen={}
                        for _,p in ipairs(groups[i]) do seen[p.localIdentifier]=true end
                        assert(#fresh[i]==#groups[i],'Queue membership changed; retry')
                        for _,p in ipairs(fresh[i]) do assert(seen[p.localIdentifier],'Queue membership changed; retry') end
                    end
                    for i in ipairs(mappings) do
                        local collection=collections[i]
                        local wanted,current,add,remove={},{},{},{}
                        for _,p in ipairs(fresh[i]) do wanted[p.localIdentifier]=true end
                        for _,p in ipairs(collection:getPhotos()) do
                            current[p.localIdentifier]=true
                            if not wanted[p.localIdentifier] then remove[#remove+1]=p end
                        end
                        for _,p in ipairs(fresh[i]) do
                            if not current[p.localIdentifier] then add[#add+1]=p end
                        end
                        if #remove>0 then collection:removePhotos(remove) end
                        if #add>0 then collection:addPhotos(add) end
                        if #fresh[i]>0 then first=first or collection end
                    end
                end)
                for i in ipairs(mappings) do
                    local actual=collections[i]:getPhotos()
                    local wanted={}
                    for _,p in ipairs(groups[i]) do wanted[p.localIdentifier]=true end
                    assert(#actual==#groups[i],'Queue count verification failed')
                    for _,p in ipairs(actual) do assert(wanted[p.localIdentifier],'Queue membership verification failed') end
                end
                if first then catalog:setActiveSources({first}) end
                Dialogs.message('Genre migration queues built',table.concat(lines,'\n')..'\nRefresh queues after processing. No photo metadata changed.','info')
            end)
        end)
    end)
    if not ok then Dialogs.message('Genre migration queues failed',tostring(err),'critical') end
end)
