local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Views=import 'LrView'
local Context=import 'LrFunctionContext'
local Binding=import 'LrBinding'
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local eligibility=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Review parent assignments',function()
            Context.callWithContext('Review parent assignments',function(context)
                local catalog=App.activeCatalog()
                local index,ids=q.build(catalog)
                local photos=catalog:getTargetPhotos()
                local counts={}
                for _,p in ipairs(photos) do
                    if eligibility.ready(p) then
                        local _,_,rows=q.compute(p,index,ids,q.overrides(catalog))
                        for _,r in ipairs(rows) do if r.removable then counts[r.path]=(counts[r.path] or 0)+1 end end
                    end
                end
                local paths={}
                for path in pairs(counts) do paths[#paths+1]=path end
                table.sort(paths)
                if #paths==0 then Dialogs.message('Parent assignment review','No potentially redundant descriptive parent assignments in selection.','info'); return end
                local items={}
                for _,path in ipairs(paths) do items[#items+1]={title=path..' ('..counts[path]..')',value=path} end
                local props=Binding.makePropertyTable(context); props.path=paths[1]
                local f=Views.osFactory()
                if Dialogs.presentModalDialog{title='Choose a direct parent to review',actionVerb='Review',contents=f:column{bind_to_object=props,
                    f:static_text{title='Only the chosen parent can be removed; descendants remain.'},
                    f:popup_menu{items=items,value=Views.bind('path'),width_in_chars=65}}}~='ok' then return end
                local chosen=props.path
                local plan,targets={},{}
                local function find(p,idx,map)
                    local _,_,rows=q.compute(p,idx,map,q.overrides(catalog))
                    for _,r in ipairs(rows) do if r.path==chosen and r.removable then return r end end
                end
                for _,p in ipairs(photos) do
                    if eligibility.ready(p) then
                        local r=find(p,index,ids)
                        if r then plan[#plan+1]={photo=p,desc=table.concat(r.descendants,'\n')}; targets[#targets+1]=p end
                    end
                end
                if #plan==0 then return end
                local dest=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not dest then return end
                if Dialogs.confirm('Remove selected direct parent assignments?',chosen..'\n'..#plan..' selected photographs have a directly assigned descendant. Confirm visually that the parent does not describe an additional unidentified subject. No definitions or descendants will be deleted.','Remove parent assignments','Cancel')~='ok' then return end
                local journal=recovery.prepare(dest[1],targets,'Remove redundant subject parent '..chosen)
                layout.gate(catalog,'Remove reviewed parent assignments',function()
                    recovery.verifyBefore(journal)
                    local live,map=q.build(catalog)
                    assert(live[chosen] and live[chosen].id==index[chosen].id,'Parent identity changed')
                    for _,e in ipairs(plan) do
                        local r=find(e.photo,live,map)
                        assert(eligibility.ready(e.photo) and r and table.concat(r.descendants,'\n')==e.desc,'Parent or descendants changed after review')
                    end
                    for _,e in ipairs(plan) do e.photo:removeKeyword(live[chosen].keyword) end
                    for _,e in ipairs(plan) do local flags,details=q.compute(e.photo,live,map,q.overrides(catalog)); q.write(e.photo,flags,details) end
                end)
                local live,map=q.build(catalog)
                for _,e in ipairs(plan) do
                    local direct=q.direct(e.photo,map)
                    assert(not direct[chosen],'Parent removal verification failed')
                    for path in e.desc:gmatch('[^\n]+') do assert(direct[path],'Descendant missing after cleanup') end
                end
                recovery.finish(journal)
                Dialogs.message('Parent assignments removed',#plan..' photographs updated. Recovery journal: '..journal.path,'info')
            end)
        end)
    end)
    if not ok then Dialogs.message('Parent assignment cleanup failed',tostring(err),'critical') end
end)
