local M={}
local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local function mod(name) return dofile(Paths.child(_PLUGIN.path,name..'.lua')) end
local layout,rules=mod('CollectionLayout'),mod('ManagedSmartCollectionRules')
local definitions={{'Workflow',rules.workflow},{'AI Ratings',rules.ratings}}

local function inspect(catalog,only)
    local actions,retained={},{}
    for _,group in ipairs(definitions) do
        local name,defs=group[1],group[2]
        if not only or only==name then
            local parent=layout.group(catalog,name)
            for _,d in ipairs(defs) do
                local qualified=name..' / '..d[1]
                local collection,container,conflict
                if parent then collection,container,conflict=layout.managedView(parent,name,d[1]) end
                if conflict or (collection and not collection:isSmartCollection()) then
                    retained[#retained+1]=qualified
                elseif not collection then
                    actions[#actions+1]={group=name,name=d[1],new=d[2],parent=container and container.localIdentifier}
                else
                    local before=collection:getSearchDescription()
                    if not rules.same(before,d[2]) then
                        local known=false
                        for _,prior in ipairs(d[3] or {}) do
                            if rules.same(before,prior) then known=true;break end
                        end
                        if known and type(collection.setSearchDescription)=='function' then
                            actions[#actions+1]={group=name,name=d[1],new=d[2],old=before,
                                id=collection.localIdentifier,parent=container.localIdentifier,collection=collection}
                        else
                            retained[#retained+1]=qualified
                        end
                    end
                end
            end
        end
    end
    return actions,retained
end

local function configure(catalog,only)
    local actions,retained=inspect(catalog,only)
    local retainedText=#retained>0 and ('\n\nFor manual review (custom or conflicting rules):\n'..table.concat(retained,'\n')) or ''
    if #actions==0 then
        Dialogs.message('Tidy smart collections','The recognised Workflow and AI Ratings views are up to date.'..retainedText,'info')
        return
    end
    local summary={}
    for _,a in ipairs(actions) do
        summary[#summary+1]=(a.collection and 'Update ' or 'Create ')..a.group..' / '..a.name
    end
    if Dialogs.confirm('Tidy smart collections?',
        table.concat(summary,'\n')..retainedText..'\n\nExisting views keep their collection identities. Apply to update the listed managed rules.',
        'Apply tidy-up','Cancel')~='ok' then return end
    layout.gate(catalog,'Tidy managed smart collections',function()
        local live=inspect(catalog,only)
        assert(#live==#actions,'Collection state changed. Preview the tidy-up again.')
        for i,a in ipairs(live) do
            local saved=actions[i]
            assert(a.group==saved.group and a.name==saved.name and a.id==saved.id and a.parent==saved.parent
                and rules.same(a.old,saved.old),'Collection rules or identity changed. Preview the tidy-up again.')
        end
        local parents={}
        for _,a in ipairs(live) do
            if a.collection then
                a.collection:setSearchDescription(a.new)
            else
                local parent=parents[a.group] or layout.group(catalog,a.group)
                if not parent then
                    local container,name=layout.destination(catalog,a.group)
                    parent=assert(catalog:createCollectionSet(name,container,false))
                end
                parents[a.group]=parent
                local _,container=layout.managedView(parent,a.group,a.name)
                assert(catalog:createSmartCollection(a.name,a.new,container,false))
            end
        end
    end)
    local remaining=inspect(catalog,only)
    assert(#remaining==0,'Some planned smart collection changes could not be verified.')
    Dialogs.message('Smart collections tidied',#actions..' managed views created or updated.'..retainedText,'info')
end

function M.run(only)
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function() configure(import('LrApplication').activeCatalog(),only) end)
        if not ok then Dialogs.message('Smart collection tidy-up failed',tostring(err),'critical') end
    end)
end
return M
