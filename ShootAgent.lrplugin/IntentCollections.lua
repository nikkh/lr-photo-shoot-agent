local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local criteria='sdktext:com.nikkh.lr-photo-shoot-agent.photographicIntent'
local definitions={
 {'Photographic Work','Photographic work'},
 {'Personal Snapshots','Personal snapshot'},
 {'Reference Photographs','Reference photograph'},
 {'Undetermined','Undetermined'},
 {'All Photographs',false}
}
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local name='Photographic Library'
        local parent=layout.find(catalog,name,true)
        assert(not layout.find(catalog,name,false),'Library name conflicts with collection')
        if not parent then
            layout.gate(catalog,'Create photographic library',function() assert(catalog:createCollectionSet(name,nil,false)) end)
            parent=assert(layout.find(catalog,name,true))
        end
        local pending={}
        for _,d in ipairs(definitions) do
            assert(not layout.find(parent,d[1],true),'Collection name conflicts with set')
            local existing=layout.find(parent,d[1],false)
            if existing then assert(existing:isSmartCollection(),'Expected Smart Collection: '..d[1])
            else pending[#pending+1]=d end
        end
        layout.gate(catalog,'Create photographic intent collections',function()
            for _,d in ipairs(pending) do
                local rules={combine='intersect',{criteria='fileFormat',operation='!=',value='VIDEO'}}
                if d[2]=='Undetermined' then
                    rules[#rules+1]={combine='union',{criteria=criteria,operation='empty',value=''},{criteria=criteria,operation='is',value=d[2]}}
                elseif d[2] then rules[#rules+1]={criteria=criteria,operation='is',value=d[2]} end
                assert(catalog:createSmartCollection(d[1],rules,parent,false))
            end
        end)
        Dialogs.message('Photographic Library',#pending..' collections created. Existing collections retained.','info')
    end)
    if not ok then Dialogs.message('Photographic Library failed',tostring(err),'critical') end
end)
