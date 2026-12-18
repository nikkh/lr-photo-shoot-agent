local T=import 'LrTasks'
local D=import 'LrDialogs'
local V=import 'LrView'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
T.startAsyncTask(function()
    local ok,err=T.pcall(function()
        local choice
        import('LrFunctionContext').callWithContext('Process photographs',function(ctx)
            local f=V.osFactory()
            local props=import('LrBinding').makePropertyTable(ctx)
            local options={
                {title='Classify or reclassify selected photos',value='ExportBatch'},
                {title='Import classification results',value='ApplyResults'}}
            local help={
                ExportBatch='Export one private ZIP with previews, metadata, keywords and available GPS. Include previously classified photos to refresh their recommendations and editing guidance.',
                ApplyResults='Check the proposed changes and import the results. Editing guidance appears in the Photo Shoot Agent metadata panel. Develop settings stay unchanged.'}
            props.command='ExportBatch'
            local function refresh() props.help=help[props.command] end
            props:addObserver('command',refresh);refresh()
            if D.presentModalDialog{title='Process photographs',actionVerb='Continue',contents=f:column{
                bind_to_object=props,spacing=f:control_spacing(),
                f:popup_menu{items=options,value=V.bind('command'),width_in_chars=55},
                f:static_text{title=V.bind('help'),width_in_chars=56,height_in_lines=7}
            }}=='ok' then choice=props.command end
        end)
        if choice then mod(choice) end
    end)
    if not ok then D.message('Processing stopped',tostring(err),'critical') end
end)
