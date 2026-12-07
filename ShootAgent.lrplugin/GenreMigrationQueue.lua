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
                local ran=false
                local first
                local result=catalog:withWriteAccessDo('Build genre migration queues',function()
                    local fresh=scan(catalog,nil)
                    for i,m in ipairs(mappings) do
                        local seen={}
                        for _,p in ipairs(groups[i]) do seen[p.localIdentifier]=true end
                        assert(#fresh[i]==#groups[i],'Queue membership changed; retry')
                        for _,p in ipairs(fresh[i]) do assert(seen[p.localIdentifier],'Queue membership changed; retry') end
                    end
                    local name='Photo Shoot Agent - Genre Migration'
                    local set
                    for _,s in ipairs(catalog:getChildCollectionSets()) do if s:getName()==name then set=s; break end end
                    if not set then set=assert(catalog:createCollectionSet(name,nil,false),'Cannot create migration collection set') end
                    for i,m in ipairs(mappings) do
                        local title='Legacy - '..m[1]
                        local collection
                        for _,c in ipairs(set:getChildCollections()) do if c:getName()==title then collection=c; break end end
                        if collection then
                            assert(not collection:isSmartCollection(),'Queue name conflicts with Smart Collection')
                            local existing=collection:getPhotos()
                            if #existing>0 then collection:removePhotos(existing) end
                        else
                            collection=assert(catalog:createCollection(title,set,false),'Cannot create migration collection')
                        end
                        if #fresh[i]>0 then collection:addPhotos(fresh[i]); first=first or collection end
                    end
                    ran=true
                end)
                assert(ran and (result=='executed' or result==nil),'Queue write did not execute')
                if first then catalog:setActiveSources({first}) end
                Dialogs.message('Genre migration queues built',table.concat(lines,'\n')..'\nRefresh queues after processing. No photo metadata changed.','info')
            end)
        end)
    end)
    if not ok then Dialogs.message('Genre migration queues failed',tostring(err),'critical') end
end)
