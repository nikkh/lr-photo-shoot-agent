local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Views=import 'LrView'
local Context=import 'LrFunctionContext'
local Binding=import 'LrBinding'
local prefs=import 'LrPrefs'.prefsForPlugin()
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'QualityPolicy.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Identification completeness',function(context)
            local catalog=App.activeCatalog()
            local index=q.build(catalog)
            local saved=q.overrides(catalog)
            local paths={}
            for path,item in pairs(index) do
                if item.children>0 and policy.completeness(path,saved)~='organisational' then paths[#paths+1]=path end
            end
            table.sort(paths)
            if #paths==0 then Dialogs.message('Identification completeness','No descriptive parent keywords found.','info'); return end
            local items={}
            for _,path in ipairs(paths) do items[#items+1]={title=path..' ['..policy.completeness(path,saved)..']',value=path} end
            local props=Binding.makePropertyTable(context)
            props.path=paths[1]; props.choice='sufficient'
            local f=Views.osFactory()
            if Dialogs.presentModalDialog{title='Identification completeness',actionVerb='Save policy',contents=f:column{
                bind_to_object=props,
                f:static_text{title='Choose a descriptive parent and its identification policy.'},
                f:popup_menu{items=items,value=Views.bind('path'),width_in_chars=70},
                f:popup_menu{items={{title='Sufficient identification — no further detail required',value='sufficient'},{title='Broad identification — further detail desirable',value='broad'},{title='Restore default policy',value='default'}},value=Views.bind('choice')},
                f:static_text{title='This changes only the audit policy, not keywords. Re-audit to update existing indicators.'}
            }}~='ok' then return end
            assert(index[props.path] and index[props.path].children>0,'Invalid parent')
            assert(props.choice=='sufficient' or props.choice=='broad' or props.choice=='default','Invalid policy')
            local all=prefs.subjectCompletenessOverrides or {}
            local copy={}
            for k,v in pairs(saved) do copy[k]=v end
            copy[props.path:lower()]=props.choice~='default' and props.choice or nil
            all[catalog:getPath()]=copy
            prefs.subjectCompletenessOverrides=all
            Dialogs.message('Identification completeness','Policy saved for '..props.path..'. Run the full subject keyword audit to update existing indicators. No keyword assignments changed.','info')
        end)
    end)
    if not ok then Dialogs.message('Identification policy failed',tostring(err),'critical') end
end)
