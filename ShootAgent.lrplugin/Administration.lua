local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Binding=import 'LrBinding'
local Context=import 'LrFunctionContext'
local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local commands={
    {title='Botanical Identification for Selected Photos...',value='BotanicalReview.lua'},
    {title='Export Geographic Evidence...',value='ExportEvidence.lua'},
    {title='Export GPS and Review Workload...',value='ExportWorkload.lua'},
    {title='Open Review Queue',value='ReviewQueue.lua'},
    {title='Resolve Review Issues...',value='ReviewActions.lua'},
    {title='Set Photographic Intent...',value='SetIntent.lua'},
    {title='Apply AI Ratings',value='ApplyAIRatings.lua'},
    {title='Refresh Selected Photo Quality',value='RefreshQualitySelection.lua'},
    {title='Acknowledge Photographic Opportunities',value='AcknowledgeOpportunity.lua'},
    {title='Review Parent Keywords...',value='ReviewParentAssignments.lua'},
    {title='Catalogue Maintenance...',value='CatalogueMaintenance.lua'},
    {title='Manage Collections...',value='ManageCollections.lua'},
    {title='Geography — Approve locality GPS reference',value='ConfigureGeoReference.lua'},
    {title='Quality — Configure identification completeness',value='ConfigureSubjectCompleteness.lua'},
    {title='Quality — Audit entire catalogue subject keywords',value='AuditCatalogueQuality.lua'},
    {title='Quality — Resolve selected intent from genre',value='ResolveIntentFromGenre.lua'},
    {title='Geography — Configure offline geographic database',value='ConfigureGeography.lua'},
    {title='Keywords — Preview unused keyword definitions',value='PreviewUnusedKeywords.lua'},
    {title='Keywords — Preview hierarchy restructuring',value='PreviewRestructure.lua'},
    {title='Keywords — Apply hierarchy restructuring',value='ApplyRestructure.lua'},
    {title='Collections — Create Photographic Library',value='IntentCollections.lua'},
    {title='Testing — Create Test Collections',value='CreateTestCollections.lua'},
    {title='Keywords — Retire production keyword assignments',value='RetireProductionKeywords.lua'},
    {title='Recovery — Restore Previous Metadata',value='RestoreMetadata.lua'},
    {title='Diagnostics — Validate classification results (without applying)',value='ValidateResults.lua'},
    {title='Diagnostics — Export metadata audit',value='Audit.lua'},
    {title='Keywords — Validate keyword architecture',value='ValidateKeywords.lua'},
    {title='Keywords — Create missing keywords',value='CreateKeywords.lua'},
    {title='Migration — Audit legacy keyword usage',value='LegacyRationalisation.lua'},
    {title='Migration — Preview keyword migration',value='PreviewMigration.lua'},
    {title='Migration — Apply additive keyword migration',value='ApplyMigration.lua'},
    {title='Migration — Remove redundant legacy assignments',value='RemoveRedundantLegacy.lua'},
    {title='Migration — Retire redundant legacy context',value='RetireLegacyContext.lua'},
    {title='Migration — Audit camera keyword retirement',value='AuditCameraRetirement.lua'},
    {title='Migration — Retire legacy camera keywords',value='RetireCameraKeywords.lua'},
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
                    f:popup_menu{items=commands,value=Views.bind('command'),width_in_chars=65},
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

