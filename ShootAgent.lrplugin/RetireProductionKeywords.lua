local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local prefs=import 'LrPrefs'.prefsForPlugin()
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local function collect(catalog,progress)
    local index=recovery.keywordIndex(catalog)
    local ids={}
    for path,k in pairs(index) do if policy.retired(path) then ids[tostring(k.localIdentifier)]={path=path,k=k} end end
    local plan,total,excluded={},0,0
    local photos=catalog:getAllPhotos()
    for i,p in ipairs(photos) do
        if progress then assert(not progress:isCanceled(),'Cancelled') end
        local remove,other={},0
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            local r=ids[tostring(k.localIdentifier)]
            if r then remove[#remove+1]=r else other=other+1 end
        end
        if #remove>0 then
            if other==0 then excluded=excluded+1
            else
                table.sort(remove,function(a,b) return a.path<b.path end)
                plan[#plan+1]={p=p,remove=remove,before=recovery.capture(p)}
                total=total+#remove
            end
        end
        if progress and i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    table.sort(plan,function(a,b) return a.before.id<b.before.id end)
    return plan,total,excluded
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Retire production keywords',function()
            Context.callWithContext('Retire production keywords',function(context)
                local catalog=App.activeCatalog()
                local progress=Progress{title='Checking retired vocabulary',functionContext=context}
                progress:setCancelable(true)
                local plan,total,excluded=collect(catalog,progress)
                progress:done()
                if total==0 then Dialogs.message('Retire production keywords','No eligible assignments. Excluded: '..excluded,'info'); return end
                local summary=total..' assignments across '..#plan..' records; '..excluded..' records excluded because no other keyword remains. Purpose, Photographic Role, Emotion, obsolete camera/orientation/setting, subjective characteristics, record shot and video genre will be retired. Project and personal metadata remain. Smart Collections using these terms may change membership. Run legacy collection cleanup first. Back up the catalogue. No definitions deleted.'
                if Dialogs.confirm('Retire production keyword assignments?',summary,'Remove','Cancel')~='ok' then return end
                local root=prefs.batchRoot
                if type(root)~='string' or Files.exists(root)~='directory' then
                    local chosen=Dialogs.runOpenPanel{title='Choose recovery journal location',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                    if not chosen then return end
                    root=chosen[1]
                end
                progress=Progress{title='Retiring production keywords',functionContext=context}
                progress:setCancelable(false)
                progress:setCaption('Preparing recovery journal')
                local photos={}
                for _,e in ipairs(plan) do photos[#photos+1]=e.p end
                local journal=recovery.prepare(root,photos,'Retire production keywords')
                progress:setCaption('Revalidating and removing assignments')
                layout.gate(catalog,'Retire production keywords',function()
                    recovery.verifyBefore(journal)
                    local fresh,n=collect(catalog,nil)
                    assert(n==total and #fresh==#plan,'Retirement plan changed')
                    for i,e in ipairs(fresh) do
                        assert(recovery.same(e.before,plan[i].before) and #e.remove==#plan[i].remove,'Retirement plan changed')
                        for j,r in ipairs(e.remove) do assert(r.path==plan[i].remove[j].path and r.k.localIdentifier==plan[i].remove[j].k.localIdentifier,'Keyword changed') end
                    end
                    for i,e in ipairs(fresh) do
                        for _,r in ipairs(e.remove) do e.p:removeKeyword(r.k) end
                        if i%50==0 then progress:setPortionComplete(i,#fresh); Tasks.yield() end
                    end
                end)
                progress:setCaption('Verifying metadata')
                for i,e in ipairs(plan) do
                    local expected={}
                    for k,v in pairs(e.before) do expected[k]=v end
                    for _,r in ipairs(e.remove) do expected['keyword:'..r.path]=nil end
                    assert(recovery.same(recovery.capture(e.p),expected),'Retirement verification failed')
                    if i%50==0 then progress:setPortionComplete(i,#plan); Tasks.yield() end
                end
                recovery.finish(journal)
                progress:done()
                Dialogs.message('Production keyword retirement verified',total..' removed. Journal: '..journal.path,'info')
            end)
        end)
    end)
    if not ok then Dialogs.message('Production keyword retirement failed',tostring(err),'critical') end
end)
