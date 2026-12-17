local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local D=import 'LrDialogs'
local Paths=import 'LrPathUtils'
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local c=App.activeCatalog()
        if not c:getTargetPhoto() then return D.message('Select photos first') end
        local photos=c:getTargetPhotos()
        local r=D.confirm('Botanical identification',#photos..' selected. Dismiss or include all broad plant and fungus terms on these photos. Existing collection filters still apply.','Dismiss','Cancel','More options')
        local mode='Dismiss'
        if r=='other' then
            r=D.confirm('Botanical identification','Include all broad botanical terms or restore automatic decisions?','Include','Cancel','Automatic')
            mode=r=='ok' and 'Include' or ''
        end
        if r~='ok' and r~='other' then return end
        local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
        local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
        layout.gate(c,'Set botanical review',function()
            local index,ids=q.build(c)
            local overrides=q.overrides(c)
            for _,p in ipairs(photos) do
                if not p:getRawMetadata('isVideo') then
                    p:setPropertyForPlugin(_PLUGIN,'botanicalReview',mode)
                    local flags,details=q.compute(p,index,ids,overrides)
                    q.write(p,flags,details)
                end
            end
        end)
    end)
    if not ok then D.message('Botanical review failed',tostring(err),'critical') end
end)

