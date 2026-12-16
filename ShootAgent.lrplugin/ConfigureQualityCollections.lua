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
        local groups={{'Health',rules.health,rules.legacyHealth},{'AI Ratings',rules.ratings,rules.legacyRatings}}
        local function inspect(parent,defs,legacy)
            local missing,repairs,conflicts={},{},{}
            for i,d in ipairs(defs) do
                local c=parent and layout.find(parent,d[1],false)
                local s=parent and layout.find(parent,d[1],true)
                if s or (c and not c:isSmartCollection()) then conflicts[#conflicts+1]=d[1]
                elseif not c then missing[#missing+1]=d
                elseif not same(c:getSearchDescription(),d[2]) then
                    if same(c:getSearchDescription(),legacy[i][2]) and type(c.setSearchDescription)=='function' then
                        repairs[#repairs+1]={c=c,old=legacy[i][2],new=d[2],name=d[1]}
                    else conflicts[#conflicts+1]=d[1] end
                end
            end
            return missing,repairs,conflicts
        end
        local count,updates,conflicts=0,0,{}
        for _,g in ipairs(groups) do
            local missing,repairs,c=inspect(layout.group(catalog,g[1]),g[2],g[3])
            count=count+#missing; updates=updates+#repairs
            for _,name in ipairs(c) do conflicts[#conflicts+1]=name end
        end
        local message=count..' new Smart Collections; '..updates..' existing 1.1.0 collections to update in place. All managed quality queues require Pick, Green, and non-video. No photograph metadata or workflow collection changes.'
        if #conflicts>0 then message=message..'\nCustom or conflicting rules retained; inspect manually: '..table.concat(conflicts,', ') end
        if count+updates==0 then Dialogs.message('Catalogue Quality',message,'info'); return end
        if Dialogs.confirm('Configure Catalogue Quality?',message,'Apply','Cancel')~='ok' then return end
        layout.gate(catalog,'Configure quality Smart Collections',function()
            local plans={}
            local totalNew,totalUpdates=0,0
            for _,g in ipairs(groups) do
                local parent=layout.group(catalog,g[1])
                local missing,repairs=inspect(parent,g[2],g[3])
                totalNew=totalNew+#missing; totalUpdates=totalUpdates+#repairs
                plans[#plans+1]={group=g,parent=parent,missing=missing,repairs=repairs}
            end
            assert(totalNew==count and totalUpdates==updates,'Collection configuration changed; retry')
            for _,plan in ipairs(plans) do
                local parent=plan.parent
                if not parent then
                    local container,name=layout.destination(catalog,plan.group[1])
                    parent=assert(catalog:createCollectionSet(name,container,false))
                end
                for _,r in ipairs(plan.repairs) do
                    assert(same(r.c:getSearchDescription(),r.old),'Rules changed: '..r.name)
                    r.c:setSearchDescription(r.new)
                end
                for _,d in ipairs(plan.missing) do assert(catalog:createSmartCollection(d[1],d[2],parent,false)) end
            end
        end)
        local remaining,custom=0,{}
        for _,g in ipairs(groups) do
            local missing,repairs,c=inspect(layout.group(catalog,g[1]),g[2],g[3])
            remaining=remaining+#missing+#repairs
            for _,name in ipairs(c) do custom[#custom+1]=name end
        end
        assert(remaining==0,'Some managed Smart Collections were not updated')
        Dialogs.message('Catalogue Quality','Configuration complete. No subject re-audit required for this filter change.'..(#custom>0 and '\nCustom or conflicting collections not changed: '..table.concat(custom,', ') or ''),'info')
    end)
    if not ok then Dialogs.message('Catalogue Quality configuration failed',tostring(err),'critical') end
end)
