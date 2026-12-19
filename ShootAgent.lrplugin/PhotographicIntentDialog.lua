local M={}
local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Binding=import 'LrBinding'
local Context=import 'LrFunctionContext'
local Paths=import 'LrPathUtils'
local function mod(name) return dofile(Paths.child(_PLUGIN.path,name..'.lua')) end
local intent,layout=mod('Intent'),mod('CollectionLayout')
local title='Set photographic intent'
local keep='keep'

local function edit(context,catalog,photos)
    if #photos==0 then
        Dialogs.message(title,'Select a photograph or a group of still photographs in Grid.','info')
        return
    end
    local props=Binding.makePropertyTable(context)
    props.choice=keep
    local items={{title='Keep current intent',value=keep}}
    for _,value in ipairs(intent.values) do items[#items+1]={title=value,value=value} end
    items[#items+1]={title='Use AI intent',value=''}
    local selected={}
    local currents={}
    for i,photo in ipairs(photos) do
        local old=intent.read(photo)
        local value=old.photographicIntent~='' and old.photographicIntent or 'Undetermined'
        local source=old.photographicIntentSource
        if source=='AI' or source=='Manual' then value=value..' ('..source..')' end
        currents[value]=true
        selected[i]=old
    end
    local current=next(currents)
    if next(currents,current) then current='Mixed intent or sources' end
    local f=Views.osFactory()
    local result=Dialogs.presentModalDialog{title=title,actionVerb='Apply',contents=f:column{bind_to_object=props,spacing=8,
        f:static_text{title=#photos..(#photos==1 and ' selected photograph' or ' selected photographs')},
        f:static_text{title='Current intent: '..current},
        f:popup_menu{items=items,value=Views.bind('choice'),width=360},
        f:static_text{title='A manual choice overrides the AI. Use AI intent clears the override and restores the AI choice if available.',width=390,height_in_lines=3}}}
    if result~='ok' or props.choice==keep then return end
    local choice=props.choice
    assert(choice=='' or intent.valid(choice),'Choose a photographic intent')
    local changes={}
    layout.gate(catalog,title,function()
        for i,photo in ipairs(photos) do
            assert(intent.same(intent.read(photo),selected[i]),'Intent changed while the dialog was open. Reopen the command.')
        end
        for i,photo in ipairs(photos) do
            local desired=intent.read(photo)
            desired.intentOverride=choice
            intent.effective(desired)
            if not intent.same(selected[i],desired) then
                intent.write(photo,desired)
                changes[#changes+1]=photo
            end
        end
    end)
    if #changes>0 then
        local ok,err=Tasks.pcall(function() mod('QualityIndex').refresh(catalog,changes) end)
        if not ok then
            Dialogs.message('Photographic intent saved',
                'The related catalogue quality indicators could not refresh. '..tostring(err),'warning')
        end
    end
    return #changes
end

function M.show(photos,after)
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            local catalog=App.activeCatalog()
            local captured=photos or (catalog:getTargetPhoto() and catalog:getTargetPhotos() or {})
            local stills={}
            for _,photo in ipairs(captured) do
                if photo:getRawMetadata('isVideo')~=true then stills[#stills+1]=photo end
            end
            local changed
            Context.callWithContext(title,function(context) changed=edit(context,catalog,stills) end)
            if after then after()
            elseif changed then
                Dialogs.message(title,changed..(changed==1 and ' photograph updated.' or ' photographs updated.'),'info')
            end
        end)
        if not ok then Dialogs.message('Photographic intent failed',tostring(err),'critical') end
    end)
end

return M
