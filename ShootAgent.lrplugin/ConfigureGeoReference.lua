local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Context=import 'LrFunctionContext'
local Binding=import 'LrBinding'
local Paths=import 'LrPathUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local geo=dofile(Paths.child(_PLUGIN.path,'GeoQuality.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'GeoQualityPolicy.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Geographic reference',function(context)
            local catalog=App.activeCatalog()
            local photos=catalog:getTargetPhotos()
            assert(#photos>0,'Select a photograph assigned to the desired locality')
            local path,conflict=policy.deepest(geo.paths(photos[1]))
            assert(path and not conflict,'Select a photograph with one unambiguous geographic path')
            local props=Binding.makePropertyTable(context)
            local old=geo.references(catalog)[path] or {}
            local native=photos[1]:getRawMetadata('gps') or {}
            props.latitude=tostring(old.latitude or native.latitude or '')
            props.longitude=tostring(old.longitude or native.longitude or '')
            props.radius=tostring(old.radiusKm or '')
            props.source=old.source or ''
            local f=Views.osFactory()
            if Dialogs.presentModalDialog{title='Approve geographic reference',actionVerb='Save reference',contents=f:column{
                bind_to_object=props,
                f:static_text{title=path},
                f:static_text{title='Enter representative coordinates and maximum approximate locality radius (0–3 km).'},
                f:row{f:static_text{title='Latitude'},f:edit_field{value=Views.bind('latitude'),width_in_chars=20}},
                f:row{f:static_text{title='Longitude'},f:edit_field{value=Views.bind('longitude'),width_in_chars=20}},
                f:row{f:static_text{title='Radius km'},f:edit_field{value=Views.bind('radius'),width_in_chars=10}},
                f:row{f:static_text{title='Source / evidence'},f:edit_field{value=Views.bind('source'),width_in_chars=40}},
                f:static_text{title='Only this exact keyword path is eligible. Existing GPS is never overwritten.'}
            }}~='ok' then return end
            local ref={latitude=tonumber(props.latitude),longitude=tonumber(props.longitude),radiusKm=tonumber(props.radius),source=props.source}
            assert(policy.reference(ref),'Invalid coordinates, radius or source')
            local all=prefs.geoQualityReferences or {}
            local refs=all[catalog:getPath()] or {}
            refs[path]=ref; all[catalog:getPath()]=refs; prefs.geoQualityReferences=all
            Dialogs.message('Geographic reference','Saved for '..path..'. Run Catalogue Maintenance to reuse for matching photographs.','info')
        end)
    end)
    if not ok then Dialogs.message('Geographic reference failed',tostring(err),'critical') end
end)
