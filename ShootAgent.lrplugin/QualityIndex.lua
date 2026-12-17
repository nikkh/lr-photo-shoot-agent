local M={}
local Paths=import 'LrPathUtils'
local policy=dofile(Paths.child(_PLUGIN.path,'QualityPolicy.lua'))
function M.build(catalog)
    local index,ids={},{}
    local function walk(k,parent)
        local name=k:getName()
        local path=parent and parent..'|'..name or name
        if not policy.eligible(path) or k:getAttributes().keywordType=='person' then return end
        local item={path=path,keyword=k,id=tostring(k.localIdentifier),children=0}
        assert(not index[path] and not ids[item.id],'Duplicate subject keyword identity')
        index[path]=item; ids[item.id]=path
        for _,child in ipairs(k:getChildren()) do
            if walk(child,path) then item.children=item.children+1 end
        end
        return true
    end
    for _,k in ipairs(catalog:getKeywords()) do if k:getName()=='~WHAT' then walk(k,nil) end end
    return index,ids
end
function M.direct(photo,ids)
    local out={}
    for _,k in ipairs(photo:getRawMetadata('keywords') or {}) do
        local path=ids[tostring(k.localIdentifier)]
        if path then out[path]=true end
    end
    return out
end
function M.allDirect(photo)
    local out={}
    local function pathOf(k)
        local parent=k:getParent()
        return parent and pathOf(parent)..'|'..k:getName() or k:getName()
    end
    for _,k in ipairs(photo:getRawMetadata('keywords') or {}) do out[pathOf(k)]=true end
    return out
end
function M.overrides(catalog)
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local all=prefs.subjectCompletenessOverrides or {}
    local key=catalog:getPath()
    local saved=all[key] or {}
    return saved
end
function M.compute(photo,index,ids,overrides)
    local direct=M.direct(photo,ids)
    local evidence=photo:getPropertyForPlugin(_PLUGIN,'aiIntentEvidence') or ''
    local genre=false
    if not evidence:find('[Botanical',1,true) then
        for path in pairs(direct) do
            local k=policy.identification(path)
            if k=='plant' or k=='fungus' then
                for _,kw in ipairs(photo:getRawMetadata('keywords') or {}) do
                    if kw:getName():lower()=='botanical photography' then
                        for p in pairs(M.allDirect(photo)) do
                            if p:lower()=='~photography|~genre|nature photography|botanical photography' then genre=true end
                        end
                        break
                    end
                end
                break
            end
        end
    end
    return policy.parents(index,direct,overrides,photo:getPropertyForPlugin(_PLUGIN,'photographicIntent') or '',evidence,photo:getPropertyForPlugin(_PLUGIN,'botanicalReview'),genre,photo:getPropertyForPlugin(_PLUGIN,'parentExceptions'))
end
function M.write(photo,flags,details)
    if (photo:getPropertyForPlugin(_PLUGIN,'qualityParentFlags') or '')~=flags then
        photo:setPropertyForPlugin(_PLUGIN,'qualityParentFlags',flags)
    end
    if (photo:getPropertyForPlugin(_PLUGIN,'qualityParentDetails') or '')~=details then
        photo:setPropertyForPlugin(_PLUGIN,'qualityParentDetails',details)
    end
end
function M.refresh(catalog,photos)
    local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
    layout.gate(catalog,'Refresh subject quality indicators',function()
        local index,ids=M.build(catalog)
        local overrides=M.overrides(catalog)
        local geo=dofile(Paths.child(_PLUGIN.path,'GeoQuality.lua'))
        local refs=geo.references(catalog)
        for _,photo in ipairs(photos) do
            if photo:getRawMetadata('isVideo')~=true then
                local flags,details=M.compute(photo,index,ids,overrides)
                M.write(photo,flags,details)
                geo.refresh(photo,refs)
            end
        end
    end)
end
return M

