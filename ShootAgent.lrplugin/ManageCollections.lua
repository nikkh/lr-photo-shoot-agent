local Paths=import 'LrPathUtils'
local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Context=import 'LrFunctionContext'
local Binding=import 'LrBinding'
local commands={
 {title='Remove redundant workflow collection…',value='RetireRedundantCollections.lua'},
 {title='Preview a simpler Collections panel',value='CompactSmartCollections.lua'},
 {title='Tidy Workflow and AI Ratings',value='TidySmartCollections.lua'},
 {title='Create or repair Photographic Library',value='IntentCollections.lua'},
 {title='Validate Smart Collections (read-only)',value='ValidateCollections.lua'},
 {title='Upgrade Catalogue Quality Smart Collections',value='ConfigureQualityCollectionsCommand.lua'},
 {title='Rationalise legacy Smart Collections',value='ProductionCollections.lua'},
 {title='Consolidate Photo Shoot Agent collections',value='ConsolidateCollections.lua'},
 {title='Restore historical batch collections',value='RestoreBatchCollections.lua'},
 {title='Export Smart Collection audit',value='SmartCollectionAudit.lua'},
}
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local chosen
        Context.callWithContext('Manage collections',function(context)
            local props=Binding.makePropertyTable(context)
            props.command=commands[1].value
            local f=Views.osFactory()
            if Dialogs.presentModalDialog{title='Photo Shoot Agent — Manage Collections',
                contents=f:column{bind_to_object=props,spacing=f:control_spacing(),
                f:popup_menu{items=commands,value=Views.bind('command'),width_in_chars=55}},
                actionVerb='Continue'}=='ok' then chosen=props.command end
        end)
        if chosen then for _,c in ipairs(commands) do if chosen==c.value then dofile(Paths.child(_PLUGIN.path,chosen)); return end end end
    end)
    if not ok then Dialogs.message('Collection management failed',tostring(err),'critical') end
end)

