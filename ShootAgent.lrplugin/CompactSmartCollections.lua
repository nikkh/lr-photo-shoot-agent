local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local function mod(name) return dofile(Paths.child(_PLUGIN.path,name..'.lua')) end
local layout,rules=mod('CollectionLayout'),mod('ManagedSmartCollectionRules')
local healthRules=mod('ValidationRules')
local healthPath='Photo Shoot Agent / '..layout.groups.Health..' / '

local function inspect(catalog)
    local sections,actions,retained={},{},{}
    for _,detail in ipairs(layout.detailGroups) do
        local parent=layout.group(catalog,detail.group)
        if parent then
            local destination=layout.find(parent,detail.name,true)
            local conflict=layout.find(parent,detail.name,false)
            local standards={}
            if detail.group=='Health' then
                for _,name in ipairs(detail.views) do
                    standards[name]={name,assert(healthRules[healthPath..name])}
                end
            else
                local definitions=detail.group=='Review' and rules.review or rules.ratings
                for _,entry in ipairs(definitions) do standards[entry[1]]=entry end
            end
            local moving={}
            for _,name in ipairs(detail.views) do
                local c=layout.find(parent,name,false)
                if c then
                    local rule=c:isSmartCollection() and c:getSearchDescription()
                    local entry=standards[name]
                    local standard=rules.same(rule,entry[2])
                    for _,old in ipairs(entry[3] or {}) do
                        if rules.same(rule,old) then standard=true;break end
                    end
                    if standard and type(c.setParent)=='function' and not conflict and
                        not (destination and (layout.find(destination,name,false) or layout.find(destination,name,true))) then
                        moving[name]=true
                        actions[#actions+1]={group=detail.group,detail=detail.name,name=name,id=c.localIdentifier,
                            parent=parent.localIdentifier,destination=destination and destination.localIdentifier,
                            collection=c,rule=rule}
                    else
                        retained[#retained+1]=detail.group..' / '..name
                    end
                end
            end
            local direct,inside={},{}
            for _,c in ipairs(parent:getChildCollections()) do
                if not moving[c:getName()] then direct[#direct+1]=c:getName() end
            end
            for _,s in ipairs(parent:getChildCollectionSets()) do
                if not destination or s.localIdentifier~=destination.localIdentifier then
                    direct[#direct+1]=s:getName()..' (set)'
                end
            end
            if destination then
                for _,c in ipairs(destination:getChildCollections()) do inside[#inside+1]=c:getName() end
                for _,s in ipairs(destination:getChildCollectionSets()) do inside[#inside+1]=s:getName()..' (set)' end
            end
            for name in pairs(moving) do inside[#inside+1]=name..'  ← move here' end
            table.sort(direct)
            table.sort(inside)
            sections[#sections+1]={name=parent:getName(),direct=direct,detail=detail.name,
                showDetails=destination~=nil or next(moving)~=nil,inside=inside}
        end
    end
    return sections,actions,retained
end

local function preview(sections,actions,retained)
    local lines={}
    for _,section in ipairs(sections) do
        lines[#lines+1]=section.name
        for _,name in ipairs(section.direct) do lines[#lines+1]='    '..name end
        if section.showDetails then
            lines[#lines+1]='    '..section.detail
            for _,name in ipairs(section.inside) do lines[#lines+1]='        '..name end
        end
        lines[#lines+1]=''
    end
    if #retained>0 then
        lines[#lines+1]='Kept in place for manual review'
        for _,name in ipairs(retained) do lines[#lines+1]='    '..name end
    end
    local f=import('LrView').osFactory()
    local n=#actions
    return Dialogs.presentModalDialog{title='Preview a simpler Collections panel',
        actionVerb=n>0 and 'Move listed collections' or 'Close',cancelVerb=n>0 and 'Cancel' or '< exclude >',
        contents=f:column{spacing=10,
            f:static_text{title=n==1 and '1 managed smart collection can move into a collapsible set.'
                or (n..' managed smart collections can move into collapsible sets.'),width=570},
            f:scrolled_view{width=590,height=330,horizontal_scroller=false,
                f:static_text{title=table.concat(lines,'\n'),width=550,height_in_lines=math.max(1,#lines)}},
            f:static_text{title='Moves preserve collection identities, rules and photos. Collapse the new sets for a shorter everyday list.',
                width=570,height_in_lines=2}}}=='ok' and n>0
end

local function run(catalog)
    local sections,actions,retained=inspect(catalog)
    if not preview(sections,actions,retained) then return end
    layout.gate(catalog,'Group managed smart collections',function()
        local _,live=inspect(catalog)
        assert(#live==#actions,'Collections changed. Preview the moves again.')
        for i,a in ipairs(live) do
            local old=actions[i]
            assert(a.group==old.group and a.name==old.name and a.id==old.id and a.parent==old.parent
                and a.destination==old.destination and rules.same(a.rule,old.rule),
                'Collections changed. Preview the moves again.')
        end
        local destinations={}
        for _,a in ipairs(live) do
            local target=destinations[a.group]
            if not target then
                local parent=assert(layout.group(catalog,a.group))
                target=layout.find(parent,a.detail,true) or assert(catalog:createCollectionSet(a.detail,parent,false))
                destinations[a.group]=target
            end
            assert(a.collection:setParent(target)~=false,'Lightroom declined the move for '..a.name)
        end
    end)
    for _,a in ipairs(actions) do
        local parent=assert(layout.group(catalog,a.group))
        local target=assert(layout.find(parent,a.detail,true))
        local c=assert(layout.find(target,a.name,false),'Moved view missing: '..a.name)
        assert(c.localIdentifier==a.id and rules.same(c:getSearchDescription(),a.rule)
            and not layout.find(parent,a.name,false),'Move verification failed: '..a.name)
    end
    Dialogs.message('Collections grouped',#actions..' managed views moved with their original rules. Collapse the new detail sets in the Collections panel.','info')
end

Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() run(import('LrApplication').activeCatalog()) end)
    if not ok then Dialogs.message('Collection grouping failed',tostring(err),'critical') end
end)
