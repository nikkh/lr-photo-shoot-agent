local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local names={'01 - Basic Classification','02 - Dynamic Keyword Creation','03 - Wildlife and Behaviour','04 - Photographic Intent','05 - Viewpoint and Inclination','06 - Geographic Classification','07 - Review and Uncertainty','08 - Metadata Protection','09 - AI Assessment','10 - Mixed Regression Test'}
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local name='Photo Shoot Agent - Testing'
        assert(not layout.find(catalog,name,false),'Testing name conflicts with collection')
        local parent=layout.find(catalog,name,true)
        if not parent then
            layout.gate(catalog,'Create test set',function() assert(catalog:createCollectionSet(name,nil,false)) end)
            parent=assert(layout.find(catalog,name,true),'Test set missing')
        end
        local missing={}
        for _,n in ipairs(names) do
            assert(not layout.find(parent,n,true),'Test collection name conflicts with set: '..n)
            local c=layout.find(parent,n,false)
            if c then assert(not c:isSmartCollection(),'Expected regular test collection: '..n)
            else missing[#missing+1]=n end
        end
        if #missing>0 then
            layout.gate(catalog,'Create test collections',function()
                for _,n in ipairs(missing) do assert(catalog:createCollection(n,parent,false)) end
            end)
        end
        for _,n in ipairs(names) do assert(layout.find(parent,n,false),'Missing test collection: '..n) end
        Dialogs.message('Test collections ready',#missing..' created; existing membership preserved.','info')
    end)
    if not ok then Dialogs.message('Test collection creation failed',tostring(err),'critical') end
end)
