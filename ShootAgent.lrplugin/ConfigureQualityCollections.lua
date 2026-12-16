local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local rules=dofile(Paths.child(_PLUGIN.path,'QualityRules.lua'))
local same=dofile(Paths.child(_PLUGIN.path,'IntentCollectionRules.lua')).same
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local groups={{'Health',rules.health},{'AI Ratings',rules.ratings}}
        local function inspect(parent,defs)
            local missing,conflicts={},{}
            for _,d in ipairs(defs) do
                local c=parent and layout.find(parent,d[1],false)
                local s=parent and layout.find(parent,d[1],true)
                if s or (c and (not c:isSmartCollection() or not same(c:getSearchDescription(),d[2]))) then
                    conflicts[#conflicts+1]=d[1]
                elseif not c then missing[#missing+1]=d end
            end
            return missing,conflicts
        end
        local count,conflicts=0,{}
        for _,g in ipairs(groups) do
            local missing,c=inspect(layout.group(catalog,g[1]),g[2])
            count=count+#missing
            for _,name in ipairs(c) do conflicts[#conflicts+1]=name end
        end
        local message=count..' new native Smart Collections. Existing collections are retained. Subject queues depend on a subject quality audit; other queues use live metadata.'
        if #conflicts>0 then message=message..'\nExisting different rules retained: '..table.concat(conflicts,', ') end
        if count==0 then Dialogs.message('Catalogue Quality',message,'info'); return end
        if Dialogs.confirm('Configure Catalogue Quality?',message,'Create','Cancel')~='ok' then return end
        layout.gate(catalog,'Configure quality Smart Collections',function()
            for _,g in ipairs(groups) do
                local parent=layout.group(catalog,g[1])
                if not parent then
                    local container,name=layout.destination(catalog,g[1])
                    parent=assert(catalog:createCollectionSet(name,container,false))
                end
                local missing=inspect(parent,g[2])
                for _,d in ipairs(missing) do assert(catalog:createSmartCollection(d[1],d[2],parent,false)) end
            end
        end)
        local missingCount=0
        for _,g in ipairs(groups) do local missing=inspect(layout.group(catalog,g[1]),g[2]); missingCount=missingCount+#missing end
        assert(missingCount==0,'Some Smart Collections missing after creation')
        Dialogs.message('Catalogue Quality','Configuration complete. Existing collections retained. Run the full subject keyword audit once.','info')
    end)
    if not ok then Dialogs.message('Catalogue Quality configuration failed',tostring(err),'critical') end
end)
