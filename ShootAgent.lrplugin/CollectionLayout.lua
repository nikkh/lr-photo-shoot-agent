local M={}
local rootName='Photo Shoot Agent'
M.groups={Workflow='01 - Workflow',Review='02 - Review',['AI Ratings']='03 - AI Ratings',['Shoot Classification Batches']='04 - Classification Batches',['Photo Shoot Agent - Genre Migration']='05 - Migration',Health='06 - Catalogue Health'}
function M.find(parent,name,sets)
    local found
    local children=sets and parent:getChildCollectionSets() or parent:getChildCollections()
    for _,c in ipairs(children) do
        if c:getName()==name then assert(not found,'Duplicate collection name: '..name); found=c end
    end
    return found
end
function M.root(catalog) return M.find(catalog,rootName,true) end
function M.group(catalog,legacy)
    local root=M.root(catalog)
    local nested=root and M.find(root,assert(M.groups[legacy]),true)
    local old=M.find(catalog,legacy,true)
    assert(not (nested and old),'Both consolidated and legacy collection sets exist: '..legacy)
    return nested or old
end
function M.destination(catalog,legacy)
    local root=M.root(catalog)
    if root then return root,M.groups[legacy] end
    return nil,legacy
end
function M.gate(catalog,label,fn)
    local ran=false
    local result=catalog:withWriteAccessDo(label,function() fn(); ran=true end)
    assert(ran and (result=='executed' or result==nil),'Collection write did not execute: '..label)
end
return M
