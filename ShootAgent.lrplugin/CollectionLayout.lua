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
M.detailGroups={
    {group='Health',name='Diagnostics',views={'Approximate GPS','Missing GPS - Resolvable',
        'Missing GPS - Unresolved','Awaiting AI Enrichment','Without Keywords','Missing Subject',
        'Unresolved Photographic Intent','Wildlife Identification Opportunities','Botanical Identification Opportunities',
        'Organisational Parent Assignments','Potentially Redundant Parent Assignments'}},
    {group='Review',name='Issue types',views={'Identification Required','Metadata Conflicts','Proposed Keywords'}},
    {group='AI Ratings',name='Individual star ratings',views={'1 star','2 stars','3 stars','4 stars','5 stars'}},
}
function M.managedView(parent,group,name)
    local view=M.find(parent,name,false)
    local conflict=M.find(parent,name,true)~=nil
    for _,detail in ipairs(M.detailGroups) do
        if detail.group==group then
            for _,viewName in ipairs(detail.views) do
                if viewName==name then
                    local nested=M.find(parent,detail.name,true)
                    if nested then
                        local nestedView=M.find(nested,name,false)
                        conflict=conflict or M.find(nested,name,true)~=nil or (view~=nil and nestedView~=nil)
                        if not view then view,parent=nestedView,nested end
                    end
                    return view,parent,conflict
                end
            end
        end
    end
    return view,parent,conflict
end

function M.referencePath(parentPath,name)
    for _,detail in ipairs(M.detailGroups) do
        local parent='Photo Shoot Agent / '..M.groups[detail.group]..' / '
        if parentPath==parent..detail.name..' / ' then
            for _,viewName in ipairs(detail.views) do
                if viewName==name then return parent..name end
            end
        end
    end
    return parentPath..name
end

function M.gate(catalog,label,fn)
    local ran=false
    local result=catalog:withWriteAccessDo(label,function() fn(); ran=true end)
    assert(ran and (result=='executed' or result==nil),'Collection write did not execute: '..label)
end
return M
