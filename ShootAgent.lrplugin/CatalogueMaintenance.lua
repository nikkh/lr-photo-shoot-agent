local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local prefs=import 'LrPrefs'.prefsForPlugin()
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'QualityPolicy.lua'))
local eligibility=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua'))
local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Catalogue maintenance',function()
            Context.callWithContext('Catalogue maintenance',function(context)
                local progress=Progress{title='Catalogue maintenance',functionContext=context}
                local function stage(label,percent)
                    progress:setCaption(label)
                    progress:setPortionComplete(percent,100)
                    Tasks.yield()
                end
                progress:setCancelable(false)
                stage('Checking collections',0)
                local catalog=App.activeCatalog()
                local configured,custom=dofile(Paths.child(_PLUGIN.path,'ConfigureQualityCollections.lua')).configure(catalog)
                if not configured then return end
                stage('Reading photographs and keywords',2)
                local photos=catalog:getAllPhotos()
                local index,ids=q.build(catalog)
                local overrides=q.overrides(catalog)
                stage('Inspecting photographs',5)
                progress:setCancelable(true)
                local plan,targets,ready,orgCount,intentCount={}, {}, {},0,0
                for i,p in ipairs(photos) do
                    if progress:isCanceled() then return end
                    if eligibility.ready(p) then
                        ready[#ready+1]=p
                        local _,_,rows=q.compute(p,index,ids,overrides)
                        local remove={}
                        for _,r in ipairs(rows) do
                            -- Only remove a non-root organisational keyword when a
                            -- descriptive descendant is directly present.
                            if r.kind=='organisational' and r.path~='~WHAT' then
                                for _,child in ipairs(r.descendants) do
                                    if child:match('[^|]+$'):sub(1,1)~='~' then remove[#remove+1]=r.path; break end
                                end
                            end
                        end
                        table.sort(remove)
                        local old=intent.read(p)
                        local fix=policy.intentCandidate(old,q.allDirect(p))
                        if #remove>0 or fix then
                            plan[#plan+1]={photo=p,remove=remove,old=old,fix=fix}
                            targets[#targets+1]=p
                            orgCount=orgCount+#remove
                            if fix then intentCount=intentCount+1 end
                        end
                    end
                    if i%100==0 then stage('Inspecting photograph '..i..' of '..#photos,5+math.floor(35*i/#photos)) end
                end
                if progress:isCanceled() then return end
                progress:setCancelable(false)
                stage('Waiting for maintenance options',40)
                local msg=#ready..' picked green stills; '..orgCount..' redundant organisational assignments; '..intentCount..' unresolved intent records with indicative genre.\nRefresh only changes private quality flags. Approving corrections removes only organisational assignments with descriptive descendants and sets genre-based intent as a manual override. No species, ratings, GPS, titles or captions changed.'
                local apply=false
                if #plan>0 then
                    local decision=Dialogs.confirm('Catalogue maintenance',msg,'Apply corrections and refresh','Cancel','Refresh only')
                    if decision=='cancel' then return end
                    apply=decision=='ok'
                else
                    if Dialogs.confirm('Catalogue maintenance',msg,'Refresh','Cancel')~='ok' then return end
                end
                if apply then
                    local root=prefs.batchRoot
                    if type(root)~='string' or Files.exists(root)~='directory' then
                        local dest=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                        if not dest then return end
                        root=dest[1]
                    end
                    stage('Preparing recovery journal',41)
                    local journal=recovery.prepare(root,targets,'Catalogue maintenance')
                    stage('Checking and applying approved corrections',44)
                    layout.gate(catalog,'Apply catalogue maintenance',function()
                        recovery.verifyBefore(journal)
                        local live,map=q.build(catalog)
                        local current=q.overrides(catalog)
                        for _,e in ipairs(plan) do
                            assert(eligibility.ready(e.photo),'Workflow eligibility changed')
                            assert(intent.same(intent.read(e.photo),e.old),'Intent changed')
                            if e.fix then assert(policy.intentCandidate(e.old,q.allDirect(e.photo)),'Genre changed') end
                            local _,_,rows=q.compute(e.photo,live,map,current)
                            local valid={}
                            for _,r in ipairs(rows) do
                                if r.kind=='organisational' and r.path~='~WHAT' then
                                    for _,child in ipairs(r.descendants) do if child:match('[^|]+$'):sub(1,1)~='~' then valid[r.path]=true end end
                                end
                            end
                            for _,path in ipairs(e.remove) do assert(valid[path] and live[path].id==index[path].id,'Parent assignment changed') end
                        end
                        for _,e in ipairs(plan) do
                            for _,path in ipairs(e.remove) do e.photo:removeKeyword(live[path].keyword) end
                            if e.fix then e.old.intentOverride='Photographic work'; intent.write(e.photo,intent.effective(e.old)) end
                        end
                    end)
                    stage('Verifying corrections',48)
                    local live,map=q.build(catalog)
                    for _,e in ipairs(plan) do
                        local direct=q.direct(e.photo,map)
                        for _,path in ipairs(e.remove) do assert(not direct[path],'Parent removal verification failed') end
                        if e.fix then assert(intent.read(e.photo).intentOverride=='Photographic work','Intent verification failed') end
                    end
                    recovery.finish(journal)
                end
                stage('Checking missing GPS positions',50)
                local gpsCount=dofile(Paths.child(_PLUGIN.path,'AssignApproximateGPS.lua')).run(catalog,ready,stage)
                stage('Refreshing photograph quality',70)
                progress:setCancelable(true)
                local count=0
                for i=1,#ready,200 do
                    if progress:isCanceled() then break end
                    local block={}
                    for j=i,math.min(i+199,#ready) do block[#block+1]=ready[j] end
                    q.refresh(catalog,block); count=count+#block
                    stage('Refreshed '..count..' of '..#ready..' photographs',70+math.floor(29*count/#ready))
                end
                if count==#ready then progress:setPortionComplete(100,100) end
                progress:done()
                Dialogs.message('Catalogue maintenance',(count<#ready and 'Refresh stopped. ' or '')..count..' of '..#ready..' quality indicators refreshed. '..gpsCount..' approximate GPS positions assigned.'..(apply and ' Approved corrections applied and journalled.' or ' No photographic metadata corrections applied.')..(#custom>0 and '\nCustom collections retained: '..table.concat(custom,', ') or ''),'info')
            end)
        end)
    end)
    if not ok then Dialogs.message('Catalogue maintenance failed',tostring(err)..'\nEarlier approved operations may already be committed; inspect before retrying.','critical') end
end)

