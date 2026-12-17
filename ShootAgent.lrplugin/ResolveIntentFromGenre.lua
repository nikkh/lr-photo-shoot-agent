local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local policy=dofile(Paths.child(_PLUGIN.path,'QualityPolicy.lua'))
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local eligibility=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua'))
local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Resolve intent from genre',function()
            local catalog=App.activeCatalog()
            local plan,targets={},{}
            for _,p in ipairs(catalog:getTargetPhotos()) do
                local old=intent.read(p)
                if eligibility.ready(p) and policy.intentCandidate(old,q.allDirect(p)) then
                    plan[#plan+1]={photo=p,old=old}
                    targets[#targets+1]=p
                end
            end
            if #plan==0 then Dialogs.message('Resolve intent','No eligible selected photographs.','info'); return end
            local dest=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
            if not dest then return end
            if Dialogs.confirm('Resolve intent from genre?',#plan..' selected photographs with undetermined intent and a qualifying direct genre assignment will be set to Photographic work as a confirmed manual override. Existing manual overrides are never changed. Genres: '..table.concat(policy.workGenres,', ')..'. Review the selected photographs first.','Apply','Cancel')~='ok' then return end
            local journal=recovery.prepare(dest[1],targets,'Resolve intent from genre')
            layout.gate(catalog,'Resolve intent from genre',function()
                recovery.verifyBefore(journal)
                for _,e in ipairs(plan) do assert(eligibility.ready(e.photo) and intent.same(intent.read(e.photo),e.old) and policy.intentCandidate(e.old,q.allDirect(e.photo)),'Intent or genre changed after confirmation') end
                for _,e in ipairs(plan) do
                    e.old.intentOverride='Photographic work'
                    intent.write(e.photo,intent.effective(e.old))
                end
            end)
            for _,e in ipairs(plan) do assert(intent.read(e.photo).intentOverride=='Photographic work','Intent verification failed; do not retry blindly') end
            recovery.finish(journal)
            q.refresh(catalog,targets)
            Dialogs.message('Intent reconciled',#plan..' photographs updated. Recovery journal: '..journal.path,'info')
        end)
    end)
    if not ok then Dialogs.message('Intent reconciliation failed',tostring(err),'critical') end
end)

