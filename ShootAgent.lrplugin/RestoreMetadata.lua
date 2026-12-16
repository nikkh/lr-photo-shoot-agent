local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local journal=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Restore Previous Metadata',function()
        local selected=Dialogs.runOpenPanel{title='Select Recovery journal (not its .after or .applied file)',canChooseFiles=true,canChooseDirectories=false,allowsMultipleSelection=false,initialDirectory=prefs.batchRoot}
        if not selected then return end
        local path=selected[1]
        assert(Paths.extension(path)=='journal','Select a Recovery-*.journal file created by version 0.8.12 or later')
        local records,operation=journal.load(path)
        local catalog=App.activeCatalog()
        local photos={}
        for _,p in ipairs(catalog:getAllPhotos()) do photos[tostring(p.localIdentifier)]=p end
        local index=journal.keywordIndex(catalog)
        local plan,skipped={},0
        for _,e in ipairs(records) do
            local p=photos[e.before.id]
            if p and journal.same(journal.capture(p,not e.after.schema,e.after.schema),e.after) then
                local valid,changes=Tasks.pcall(function() return journal.plan(e,index) end)
                if valid then
                    if #changes.add+#changes.remove>0 or next(changes.text) or next(changes.review) then
                        plan[#plan+1]={photo=p,entry=e,changes=changes}
                    end
                else skipped=skipped+1 end
            else skipped=skipped+1 end
        end
        if #plan==0 then Dialogs.message('Restore Previous Metadata','No safe changes to restore. '..skipped..' photographs excluded because metadata or keyword identity changed.','info'); return end
        local summary=operation..'\n'..#plan..' photographs to restore; '..skipped..' excluded.\nRestore titles, captions, native stars, eligible keyword assignments and review state changed by the operation. New journals also restore intent, enrichment status, geographic metadata and GPS when recorded. Older journals do not contain these fields. Classification history, AI assessments, colour labels and keyword definitions remain intact.'
        if Dialogs.confirm('Restore Previous Metadata?',summary,'Restore','Cancel')~='ok' then return end
        local targets={}
        for _,e in ipairs(plan) do targets[#targets+1]=e.photo end
        local undo=journal.prepare(Paths.parent(path),targets,'Restore '..operation)
        local ran=false
        local result=catalog:withWriteAccessDo('Restore Previous Metadata',function()
            journal.verifyBefore(undo)
            local live=journal.keywordIndex(catalog)
            for _,e in ipairs(plan) do
                assert(journal.same(journal.capture(e.photo,not e.entry.after.schema,e.entry.after.schema),e.entry.after),'Metadata changed after confirmation')
                e.changes=journal.plan(e.entry,live)
            end
            for _,e in ipairs(plan) do journal.apply(e.photo,e.changes) end
            ran=true
        end)
        assert(ran and (result=='executed' or result==nil),'Restore write did not execute')
        for _,e in ipairs(plan) do
            local expected={}
            for k,v in pairs(e.entry.after) do expected[k]=v end
            for k in pairs(expected) do if k:match('^keyword:') then expected[k]=nil end end
            for k,v in pairs(e.entry.before) do if k:match('^keyword:') then expected[k]=v end end
            for k,v in pairs(e.changes.text) do expected[k]=v end
            for k,v in pairs(e.changes.review) do expected[k]=v end
            assert(journal.same(journal.capture(e.photo,not e.entry.after.schema,e.entry.after.schema),expected),'Restore verification failed; inspect journal before retrying')
        end
        journal.finish(undo)
        dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,targets)
        local marker=assert(io.open(path..'.restored','wb'))
        assert(marker:write(undo.path..'\n')); assert(marker:close())
        if skipped>0 then Dialogs.message('Restore completed with exclusions',summary..'\nExcluded photographs were not modified. This journal has been consumed; inspect excluded photographs manually.','warning') end
        end)
    end)
    if not ok then Dialogs.message('Restore Previous Metadata failed',tostring(err),'critical') end
end)
