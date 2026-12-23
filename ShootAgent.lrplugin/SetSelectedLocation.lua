local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local photos=catalog:getTargetPhoto() and catalog:getTargetPhotos() or {}
        dofile(Paths.child(_PLUGIN.path,'CatalogueHealth.lua')).setLocation(catalog,photos)
    end)
    if not ok then Dialogs.message('Set location stopped',tostring(err),'critical') end
end)
