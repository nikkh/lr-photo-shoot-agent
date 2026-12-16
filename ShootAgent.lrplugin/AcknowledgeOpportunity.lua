local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'GeoQualityPolicy.lua'))
local ready=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua')).ready
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local photos=catalog:getTargetPhotos()
        layout.gate(catalog,'Acknowledge selected opportunities',function()
            for _,p in ipairs(photos) do
                local pair=policy.ratingPair(p:getPropertyForPlugin(_PLUGIN,'aiRating'),p:getRawMetadata('rating'))
                if ready(p) and pair and p:getPropertyForPlugin(_PLUGIN,'photographicIntent')=='Photographic work' then
                    p:setPropertyForPlugin(_PLUGIN,'opportunityAcknowledged',pair)
                end
            end
        end)
        dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,photos)
    end)
    if not ok then Dialogs.message('Acknowledge opportunities failed',tostring(err),'critical') end
end)
