local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Binding=import 'LrBinding'
local Context=import 'LrFunctionContext'
local Paths=import 'LrPathUtils'
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local photos=App.activeCatalog():getTargetPhotos()
        if #photos==0 then Dialogs.message('Review issues','Select photographs first.','info'); return end
        local review=dofile(Paths.child(_PLUGIN.path,'Review.lua'))
        if #photos==1 then review.run('individual'); return end
        local chosen
        Context.callWithContext('Review actions',function(context)
            local props=Binding.makePropertyTable(context)
            props.action='approve'
            local f=Views.osFactory()
            if Dialogs.presentModalDialog{
                title='Resolve review issues',
                contents=f:column{bind_to_object=props,spacing=f:control_spacing(),
                    f:static_text{title=#photos..' photographs selected'},
                    f:popup_menu{value=Views.bind('action'),width_in_chars=55,items={
                        {title='Approve shared keyword proposal',value='approve'},
                        {title='Decline shared keyword proposal',value='decline'},
                        {title='Close obsolete placeholder reviews',value='cleanup'},
                        {title='Mark ALL selected issues manually resolved',value='resolve'},
                    }},
                    f:static_text{title='Existing confirmation and validation checks apply.'},
                },actionVerb='Continue'}=='ok' then chosen=props.action end
        end)
        if chosen then review.run(chosen) end
    end)
    if not ok then Dialogs.message('Review actions failed',tostring(err),'critical') end
end)
