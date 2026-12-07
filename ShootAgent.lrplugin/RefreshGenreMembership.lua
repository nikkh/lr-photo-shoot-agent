local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local M={}
local mappings={
 {'Wildlife','~PHOTOGRAPHY|~Genre|wildlife photography'},
 {'Macro','~PHOTOGRAPHY|~Genre|macro photography'},
 {'Urban','~PHOTOGRAPHY|~Genre|urban photography'},
 {'Rural','~PHOTOGRAPHY|~Genre|rural photography'},
 {'Documentary under Food','~PHOTOGRAPHY|~Genre|food photography|documentary photography'},
}
function M.refresh(catalog,photos)
    local parent=layout.group(catalog,'Photo Shoot Agent - Genre Migration')
    if not parent then return end
    local index=recovery.keywordIndex(catalog)
    local targets={}
    for _,p in ipairs(photos) do targets[p.localIdentifier]=p end
    layout.gate(catalog,'Refresh genre migration membership',function()
        for _,m in ipairs(mappings) do
            local c=layout.find(parent,'Legacy - '..m[1],false)
            if c then
                assert(not c:isSmartCollection(),'Migration collection type conflict')
                local current,add,remove={},{},{}
                for _,p in ipairs(c:getPhotos()) do current[p.localIdentifier]=true end
                local k=index[m[2]]
                for id,p in pairs(targets) do
                    local wanted=false
                    if k then for _,assigned in ipairs(p:getRawMetadata('keywords') or {}) do
                        if assigned.localIdentifier==k.localIdentifier then wanted=true; break end
                    end end
                    if wanted and not current[id] then add[#add+1]=p end
                    if not wanted and current[id] then remove[#remove+1]=p end
                end
                if #remove>0 then c:removePhotos(remove) end
                if #add>0 then c:addPhotos(add) end
            end
        end
    end)
end
return M
