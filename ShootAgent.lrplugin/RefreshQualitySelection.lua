local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local photos=catalog:getTargetPhotos()
        if #photos>0 then dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,photos) end
    end)
    if not ok then Dialogs.message('Subject quality refresh failed',tostring(err),'critical') end
end)
