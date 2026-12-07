local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Binding=import 'LrBinding'
local Context=import 'LrFunctionContext'
local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local commands={
    {title='Build or refresh genre migration queues',value='GenreMigrationQueue.lua'},
    {title='Retire redundant legacy context',value='RetireLegacyContext.lua'},
    {title='Retire legacy camera keywords',value='RetireCameraKeywords.lua'},
    {title='Audit camera keyword retirement',value='AuditCameraRetirement.lua'},
    {title='Remove redundant legacy assignments',value='RemoveRedundantLegacy.lua'},
    {title='Audit legacy keyword usage',value='LegacyRationalisation.lua'},
    {title='Restore Previous Metadata',value='RestoreMetadata.lua'},
    {title='Validate classification results (without applying)',value='ValidateResults.lua'},
    {title='Export metadata audit',value='Audit.lua'},
    {title='Export Smart Collection audit',value='SmartCollectionAudit.lua'},
    {title='Configure Workflow Smart Collections',value='ConfigureWorkflow.lua'},
    {title='Configure AI Rating Smart Collections',value='ConfigureAIRatings.lua'},
    {title='Validate keyword architecture',value='ValidateKeywords.lua'},
    {title='Preview keyword migration',value='PreviewMigration.lua'},
    {title='Create missing keywords',value='CreateKeywords.lua'},
    {title='Apply additive keyword migration',value='ApplyMigration.lua'},
    {title='Restore batch collections',value='RestoreBatchCollections.lua'},
}
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local chosen
        Context.callWithContext('Shoot Agent administration',function(context)
            local props=Binding.makePropertyTable(context)
            props.command=commands[1].value
            local f=Views.osFactory()
            local result=Dialogs.presentModalDialog{
                title='Photo Shoot Agent — Administration',
                contents=f:column{
                    bind_to_object=props,
                    spacing=f:control_spacing(),
                    f:static_text{title='Select a maintenance or diagnostic operation.'},
                    f:popup_menu{items=commands,value=Views.bind('command'),width_in_chars=45},
                    f:static_text{title='Existing confirmation and safety checks still apply.'},
                },
                actionVerb='Continue',
            }
            if result=='ok' then chosen=props.command end
        end)
        if chosen then
            for _,command in ipairs(commands) do
                if chosen==command.value then
                    dofile(Paths.child(_PLUGIN.path,command.value))
                    return
                end
            end
            error('Unknown administration operation')
        end
    end)
    if not ok then Dialogs.message('Photo Shoot Agent — administration failed',tostring(err),'critical') end
end)
