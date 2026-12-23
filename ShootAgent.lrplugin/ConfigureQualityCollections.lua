local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local old=dofile(Paths.child(_PLUGIN.path,'QualityRules.lua'))
local v12=dofile(Paths.child(_PLUGIN.path,'QualityCollectionsV12.lua'))
local desired=dofile(Paths.child(_PLUGIN.path,'QualityCollectionsV13.lua')).build(v12)
local same=dofile(Paths.child(_PLUGIN.path,'IntentCollectionRules.lua')).same
local M={}
local function defsMap(defs)
    local out={}
    for _,d in ipairs(defs) do out[d[1]]=d[2] end
    return out
end
local groups={
    {name='Health',desired=desired.health,old={old.health,old.legacyHealth,v12.oldHealth,v12.health}},
    {name='AI Ratings',desired=desired.ratings,old={old.ratings,old.legacyRatings,v12.oldRatings,v12.ratings}}
}
local function inspect(catalog)
    local actions,conflicts={},{}
    for _,group in ipairs(groups) do
        local parent=layout.group(catalog,group.name)
        local want=defsMap(group.desired)
        local fingerprints={}
        for _,defs in ipairs(group.old) do
            for _,d in ipairs(defs) do
                fingerprints[d[1]]=fingerprints[d[1]] or {}
                fingerprints[d[1]][#fingerprints[d[1]]+1]=d[2]
            end
        end
        local function known(c,name)
            if not c:isSmartCollection() then return false end
            for _,rule in ipairs(fingerprints[name] or {}) do
                if same(c:getSearchDescription(),rule) then return true end
            end
            return false
        end
        for _,d in ipairs(group.desired) do
            local c,_,conflict
            if parent then c,_,conflict=layout.managedView(parent,group.name,d[1]) end
            if conflict then conflicts[#conflicts+1]=group.name..' / '..d[1]
            elseif not c then actions[#actions+1]={group=group.name,name=d[1],op='create',new=d[2]}
            elseif c:isSmartCollection() and same(c:getSearchDescription(),d[2]) then
            elseif known(c,d[1]) and type(c.setSearchDescription)=='function' then
                actions[#actions+1]={group=group.name,name=d[1],op='update',c=c,id=c.localIdentifier,old=c:getSearchDescription(),new=d[2]}
            else conflicts[#conflicts+1]=group.name..' / '..d[1] end
        end
        if parent then
            for _,c in ipairs(parent:getChildCollections()) do
                local name=c:getName()
                local retire=(group.name=='AI Ratings' and name:match('^AI Rating [—%-]+ Differs from Native')) or (group.name=='Health' and name=='Missing GPS')
                if (fingerprints[name] or retire) and not want[name] then
                    if (known(c,name) or (retire and c:isSmartCollection())) and type(c.delete)=='function' then
                        actions[#actions+1]={group=group.name,name=name,op='delete',c=c,id=c.localIdentifier,old=c:getSearchDescription()}
                    else conflicts[#conflicts+1]=group.name..' / '..name end
                end
            end
        end
    end
    table.sort(actions,function(a,b) return a.group..a.name<b.group..b.name end)
    return actions,conflicts
end
function M.configure(catalog)
    local actions,conflicts=inspect(catalog)
    if #actions==0 then return true,conflicts end
    local lines={}
    for _,a in ipairs(actions) do lines[#lines+1]=a.op..': '..a.group..' / '..a.name end
    local msg=table.concat(lines,'\n')..'\nOnly recognised standard Smart Collections and the explicitly retired legacy Missing GPS / AI Rating Differs from Native views inside managed groups are removed. No photographs or personal collections are deleted.'
    if #conflicts>0 then msg=msg..'\nCustom rules retained: '..table.concat(conflicts,', ') end
    if Dialogs.confirm('Upgrade catalogue quality collections?',msg,'Apply upgrade','Cancel')~='ok' then return false,conflicts end
    layout.gate(catalog,'Upgrade catalogue quality collections',function()
        local live=inspect(catalog)
        assert(#live==#actions,'Collection state changed; run again')
        for i,a in ipairs(live) do
            local before=actions[i]
            assert(a.name==before.name and a.group==before.group and a.op==before.op and a.id==before.id and same(a.old,before.old) and same(a.new,before.new),'Collection changed after confirmation')
        end
        -- Create/update replacement views before removing old views.
        for _,a in ipairs(live) do
            if a.op=='create' then
                local parent=layout.group(catalog,a.group)
                if not parent then local container,name=layout.destination(catalog,a.group); parent=assert(catalog:createCollectionSet(name,container,false)) end
                local destination=parent
                for _,detail in ipairs(layout.detailGroups) do
                    if detail.group==a.group then
                        for _,name in ipairs(detail.views) do
                            if name==a.name then destination=layout.find(parent,detail.name,true) or parent end
                        end
                    end
                end
                assert(catalog:createSmartCollection(a.name,a.new,destination,false))
            elseif a.op=='update' then a.c:setSearchDescription(a.new) end
        end
        for _,a in ipairs(live) do if a.op=='delete' then a.c:delete() end end
    end)
    local remaining,custom=inspect(catalog)
    assert(#remaining==0,'Managed collection migration incomplete; rerun after inspection')
    return true,custom
end
function M.run()
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            local applied,custom=M.configure(App.activeCatalog())
            if applied then Dialogs.message('Catalogue quality collections','Configuration complete.'..(#custom>0 and '\nCustom rules retained: '..table.concat(custom,', ') or ''),'info') end
        end)
        if not ok then Dialogs.message('Catalogue quality configuration failed',tostring(err),'critical') end
    end)
end
return M
