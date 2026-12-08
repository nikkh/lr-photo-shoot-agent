local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local spec=dofile(Paths.child(_PLUGIN.path,'IntentCollectionRules.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local name='Photographic Library'
        local parent=layout.find(catalog,name,true)
        assert(not layout.find(catalog,name,false),'Library name conflicts with collection')
        local pending,repairs={},{}
        for _,d in ipairs(spec.definitions) do
            local rules=spec.rules(d[2])
            local existing
            if parent then
                assert(not layout.find(parent,d[1],true),'Collection name conflicts with set')
                existing=layout.find(parent,d[1],false)
            end
            if existing then
                assert(existing:isSmartCollection(),'Expected Smart Collection: '..d[1])
                if not spec.same(existing:getSearchDescription(),rules) then
                    assert(type(existing.setSearchDescription)=='function','SDK cannot repair rules: '..d[1])
                    repairs[#repairs+1]={name=d[1],collection=existing,id=existing.localIdentifier,old=existing:getSearchDescription(),rules=rules}
                end
            else pending[#pending+1]={name=d[1],rules=rules} end
        end
        if #pending==0 and #repairs==0 then
            Dialogs.message('Photographic Library','All five standard Smart Collections are up to date.','info')
            return
        end
        if #repairs>0 then
            local names={}
            for _,r in ipairs(repairs) do names[#names+1]=r.name end
            if Dialogs.confirm('Repair Photographic Library rules?',
                'Update these existing Smart Collections to the standard intent rules:\n'..table.concat(names,'\n')..
                '\n\nCustom rules in these named collections will be replaced. Collection identities and photograph metadata are preserved.',
                'Repair','Cancel')~='ok' then return end
        end
        if not parent then
            layout.gate(catalog,'Create photographic library',function() assert(catalog:createCollectionSet(name,nil,false)) end)
            parent=assert(layout.find(catalog,name,true))
        end
        layout.gate(catalog,'Create or repair photographic intent collections',function()
            for _,r in ipairs(repairs) do
                local c=assert(layout.find(parent,r.name,false),'Collection missing: '..r.name)
                assert(c.localIdentifier==r.id and spec.same(c:getSearchDescription(),r.old),'Collection changed since confirmation: '..r.name)
                c:setSearchDescription(r.rules)
            end
            for _,d in ipairs(pending) do
                assert(not layout.find(parent,d.name,false) and not layout.find(parent,d.name,true),'Collection appeared: '..d.name)
                assert(catalog:createSmartCollection(d.name,d.rules,parent,false))
            end
        end)
        for _,r in ipairs(repairs) do
            local c=assert(layout.find(parent,r.name,false),'Repaired collection missing: '..r.name)
            assert(c.localIdentifier==r.id,'Collection identity changed: '..r.name)
        end
        for _,d in ipairs(spec.definitions) do
            local c=assert(layout.find(parent,d[1],false),'Collection missing: '..d[1])
            assert(c:isSmartCollection() and spec.same(c:getSearchDescription(),spec.rules(d[2])),'Rule verification failed: '..d[1])
        end
        Dialogs.message('Photographic Library',#pending..' collections created. '..#repairs..' repaired in place. Photograph metadata unchanged.','info')
    end)
    if not ok then Dialogs.message('Photographic Library failed',tostring(err),'critical') end
end)
