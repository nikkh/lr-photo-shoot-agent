local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local function rule(criteria,operation,value)
    return {criteria=criteria,operation=operation,value=value}
end
local function desc(...)
    local t={...}; t.combine='intersect'; return t
end
local defs={
    {'01 - Awaiting Assessment',desc(rule('pick','==',0))},
    {'02 - Awaiting Development',desc(rule('pick','==',1),rule('labelColor','==','none'))},
    {'03 - Awaiting Classification',desc(rule('labelColor','==',2),rule('pick','!=',-1),rule('fileFormat','!=','VIDEO'))},
    {'04 - Ready for Use',desc(rule('pick','==',1),rule('labelColor','==',3))},
    {'05 - Rejected',desc(rule('pick','==',-1),rule('labelColor','!=',1))},
    {'06 - To Delete',desc(rule('pick','==',-1),rule('labelColor','==',1))},
}
local function findSet(catalog)
    local found
    for _,s in ipairs(catalog:getChildCollectionSets()) do
        if s:getName()=='Workflow' then assert(not found,'Duplicate Workflow set'); found=s end
    end
    for _,c in ipairs(catalog:getChildCollections()) do
        assert(c:getName()~='Workflow','Workflow name conflicts with a collection')
    end
    return found
end
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function inspect(parent)
    local existing={}
    if not parent then return existing end
    for _,d in ipairs(defs) do
        for _,s in ipairs(parent:getChildCollectionSets()) do
            assert(s:getName()~=d[1],'Collection set name conflict: '..d[1])
        end
        for _,c in ipairs(parent:getChildCollections()) do
            if c:getName()==d[1] then
                assert(not existing[d[1]],'Duplicate name: '..d[1])
                assert(c:isSmartCollection(),'Regular collection name conflict: '..d[1])
                assert(same(c:getSearchDescription(),d[2]),'Existing rules differ; retained without change: '..d[1])
                existing[d[1]]=c
            end
        end
    end
    return existing
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local parent=findSet(catalog)
        local existing=inspect(parent)
        local missing=0
        for _,d in ipairs(defs) do if not existing[d[1]] then missing=missing+1 end end
        if missing==0 then
            Dialogs.message('Workflow collections verified','All six collections already exist with expected rules. No changes.','info')
            return
        end
        if Dialogs.confirm('Configure Workflow Smart Collections?',missing..' new collections will be created. Existing collections and photographic metadata will not be changed.','Create','Cancel')~='ok' then return end
        if not parent then
            catalog:withWriteAccessDo('Create Workflow set',function()
                if not findSet(catalog) then assert(catalog:createCollectionSet('Workflow',nil,false)) end
            end)
            parent=assert(findSet(catalog),'Workflow set not created')
        end
        local ran=false
        catalog:withWriteAccessDo('Create workflow smart collections',function()
            local current=inspect(parent)
            for _,d in ipairs(defs) do
                if not current[d[1]] then assert(catalog:createSmartCollection(d[1],d[2],parent,false),'Cannot create '..d[1]) end
            end
            ran=true
        end)
        assert(ran,'Collection write did not execute')
        local verified=inspect(parent)
        local summary={}
        for _,d in ipairs(defs) do
            local c=assert(verified[d[1]],'Collection missing: '..d[1])
            summary[#summary+1]=d[1]..': '..#c:getPhotos()
        end
        Dialogs.message('Workflow collections configured',table.concat(summary,'\n')..'\nExisting collections retained.','info')
    end)
    if not ok then Dialogs.message('Workflow configuration failed',tostring(err),'critical') end
end)
