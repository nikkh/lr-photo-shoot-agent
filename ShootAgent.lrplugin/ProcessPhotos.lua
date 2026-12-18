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
            local catalog=import('LrApplication').activeCatalog()
            local model=mod('StudioModel')
            local s=model.stats()
            if catalog:getTargetPhoto() then
                for i,p in ipairs(catalog:getTargetPhotos()) do
                    model.add(s,p)
                    if i%100==0 then T.yield() end
                end
            end
            local options={
                {title='Get editing advice and critique',value='CreativeExport'},
                {title='Export for classification',value='ExportBatch'},
                {title='Import classification results',value='ApplyResults'}}
            local help={
                CreativeExport=string.format('%d unlabelled for composition and crop advice\n%d yellow or green for constructive critique\n%d excluded (rejected, red, video or other labels)\n\nCreate a private ZIP for feedback in chat. No catalogue changes.',s.edit,s.critique,s.other),
                ExportBatch='Export the selection for full classification using the existing workflow. Includes metadata, keywords and available GPS. The advice label rules do not apply here.',
                ApplyResults='Choose a classification result to validate and apply in Lightroom. Creative feedback ZIPs are for use in chat only.'}
            props.command='CreativeExport'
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
