local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Binding=import 'LrBinding'
local Context=import 'LrFunctionContext'
local Paths=import 'LrPathUtils'
local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Set photographic intent',function(context)
            local catalog=App.activeCatalog()
            local photos=catalog:getTargetPhotos()
            assert(#photos>0,'Select photographs first')
            local props=Binding.makePropertyTable(context)
            props.choice=intent.values[1]
            local items={}
            for _,v in ipairs(intent.values) do items[#items+1]={title=v,value=v} end
            items[#items+1]={title='Clear manual override',value=''}
            local f=Views.osFactory()
            if Dialogs.presentModalDialog{title='Photographic Intent',actionVerb='Apply',contents=f:column{bind_to_object=props,f:static_text{title='Set intent for '..#photos..' selected photographs.'},f:popup_menu{items=items,value=Views.bind('choice')}}}~='ok' then return end
            assert(props.choice=='' or intent.valid(props.choice),'Invalid choice')
            layout.gate(catalog,'Set photographic intent',function()
                for _,p in ipairs(photos) do
                    local t=intent.read(p)
                    t.intentOverride=props.choice
                    intent.write(p,intent.effective(t))
                end
            end)
            dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,photos)
            Dialogs.message('Photographic Intent',#photos..' photographs updated.','info')
        end)
    end)
    if not ok then Dialogs.message('Photographic Intent failed',tostring(err),'critical') end
end)
