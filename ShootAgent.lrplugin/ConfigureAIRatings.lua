local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local function rule(criteria,operation,value)
    return {criteria=criteria,operation=operation,value=value}
end
local function desc(...)
    local t={...}; t.combine='intersect'; return t
end
local field='sdktext:com.nikkh.lr-photo-shoot-agent.aiRating'
local function rated(value)
    return desc(rule(field,'all',value),rule('fileFormat','!=','VIDEO'))
end
local defs={}
for i=5,1,-1 do
    defs[#defs+1]={tostring(i)..(i==1 and ' star' or ' stars'),rated(tostring(i))}
end
defs[#defs+1]={'Four stars and above',desc(
    {combine='union',rule(field,'all','4'),rule(field,'all','5')},
    rule('fileFormat','!=','VIDEO'))}
defs[#defs+1]={'Not assessed',desc(rule(field,'empty',''),rule('fileFormat','!=','VIDEO'),rule('pick','!=',-1))}
local function findSet(catalog)
    local found
    for _,s in ipairs(catalog:getChildCollectionSets()) do
        if s:getName()=='AI Ratings' then assert(not found,'Duplicate AI Ratings set'); found=s end
    end
    for _,c in ipairs(catalog:getChildCollections()) do
        assert(c:getName()~='AI Ratings','AI Ratings name conflicts with a collection')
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
            Dialogs.message('AI Ratings collections verified','All seven collections already exist with expected rules. No changes.','info')
            return
        end
        if Dialogs.confirm('Configure AI Ratings Smart Collections?',missing..' new collections will be created. Existing collections and photographic metadata will not be changed.','Create','Cancel')~='ok' then return end
        if not parent then
            catalog:withWriteAccessDo('Create AI Ratings set',function()
                if not findSet(catalog) then assert(catalog:createCollectionSet('AI Ratings',nil,false)) end
            end)
            parent=assert(findSet(catalog),'AI Ratings set not created')
        end
        local ran=false
        catalog:withWriteAccessDo('Create AI rating smart collections',function()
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
        Dialogs.message('AI Ratings collections configured',table.concat(summary,'\n')..'\nExisting collections retained.','info')
    end)
    if not ok then Dialogs.message('AI Ratings configuration failed',tostring(err),'critical') end
end)
