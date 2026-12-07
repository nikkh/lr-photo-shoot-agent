local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local prefs=import 'LrPrefs'.prefsForPlugin()
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local prefix='~PHOTOGRAPHY|~Type of Camera|'
local names={'DSLR','Phone','Unknown'}
local function checkDependencies(catalog)
    local function walk(parent)
        for _,c in ipairs(parent:getChildCollections()) do
            if c:isSmartCollection() then
                local d=c:getSearchDescription()
                assert(type(d)=='table','Cannot inspect collection: '..c:getName())
                local function inspect(v,depth)
                    assert(depth<40,'Unexpected rule nesting')
                    if type(v)~='table' then return end
                    if type(v.criteria)=='string' then
                        local criterion=v.criteria:lower()
                        if criterion:find('keyword',1,true) or criterion=='all' or criterion=='text' then
                            local op=tostring(v.operation or '')
                            if criterion~='keywords' or (op~='empty' and op~='notEmpty') then
                                assert(criterion=='keywords' and (op=='any' or op=='noneOf' or op=='all' or op=='contains' or op=='notContains'),'Unverified collection dependency: '..c:getName())
                                assert(type(v.value)=='string' and v.value:match('%S'),'Broad collection dependency: '..c:getName())
                                assert(v.value2==nil or v.value2=='','Additional search operand: '..c:getName())
                                for token in v.value:lower():gmatch('[%w~]+') do
                                    for _,name in ipairs(names) do
                                        assert(not (prefix..name):lower():find(token,1,true),'Potential camera keyword dependency: '..c:getName()..' ('..token..')')
                                    end
                                end
                            end
                        end
                    end
                    for _,x in pairs(v) do if type(x)=='table' then inspect(x,depth+1) end end
                end
                inspect(d,0)
            end
        end
        for _,s in ipairs(parent:getChildCollectionSets()) do walk(s) end
    end
    walk(catalog)
end
local function build(catalog,progress)
    checkDependencies(catalog)
    local index=recovery.keywordIndex(catalog)
    local ids,counts={},{}
    for _,name in ipairs(names) do
        local k=index[prefix..name]
        counts[name]=0
        if k then
            assert(#k:getChildren()==0,'Camera keyword has children: '..name)
            ids[k.localIdentifier]={name=name,keyword=k}
        end
    end
    local plan,total,excluded,missing= {},0,0,0
    local photos=catalog:getAllPhotos()
    for i,p in ipairs(photos) do
        assert(not progress or not progress:isCanceled(),'Cancelled')
        local remove,other={},0
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            if ids[k.localIdentifier] then remove[#remove+1]=ids[k.localIdentifier]
            else other=other+1 end
        end
        if #remove>0 then
            if other==0 then excluded=excluded+1
            else
                table.sort(remove,function(a,b) return a.name<b.name end)
                local model=p:getFormattedMetadata('cameraModel') or ''
                if not model:match('%S') or model:lower()=='unknown' or model=='-' or model=='—' then missing=missing+1 end
                for _,r in ipairs(remove) do counts[r.name]=counts[r.name]+1; total=total+1 end
                plan[#plan+1]={photo=p,remove=remove,before=recovery.capture(p),model=model}
            end
        end
        if progress and i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    table.sort(plan,function(a,b) return a.before.id<b.before.id end)
    return plan,total,counts,excluded,missing
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Retire camera keywords',function()
        Context.callWithContext('Retire camera keywords',function(context)
            local catalog=App.activeCatalog()
            local progress=Progress{title='Checking camera keyword retirement',functionContext=context}
            progress:setCancelable(true)
            local plan,total,counts,excluded,missing=build(catalog,progress)
            progress:done()
            local summary=total..' assignments on '..#plan..' catalogue records.\nDSLR: '..counts.DSLR..'\nPhone: '..counts.Phone..'\nUnknown: '..counts.Unknown..
                '\n\nRecords without native camera model: '..missing..'\nExcluded (no other direct keywords): '..excluded..
                '\n\nHistorical camera categories will be removed, including from future exports. Native camera metadata and keyword definitions will remain. Back up the catalogue before applying.'
            if total==0 then Dialogs.message('Camera keyword retirement',summary,'info'); return end
            if Dialogs.confirm('Retire legacy camera keywords?',summary,'Remove','Cancel')~='ok' then return end
            local root=prefs.batchRoot
            if type(root)~='string' or Files.exists(root)~='directory' then
                local chosen=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not chosen then return end
                root=chosen[1]
            end
            progress=Progress{title='Preparing recovery journal',functionContext=context}
            progress:setCancelable(false)
            local targets={}
            for _,e in ipairs(plan) do targets[#targets+1]=e.photo end
            local journal=recovery.prepare(root,targets,'Retire legacy camera keywords')
            progress:setCaption('Revalidating and removing assignments')
            local ran=false
            local result=catalog:withWriteAccessDo('Retire legacy camera keywords',function()
                recovery.verifyBefore(journal)
                local fresh,n=build(catalog,nil)
                assert(n==total and #fresh==#plan,'Retirement plan changed; retry')
                for i,e in ipairs(fresh) do
                    local old=plan[i]
                    assert(recovery.same(e.before,old.before) and e.model==old.model and #e.remove==#old.remove,'Retirement plan changed')
                    for j,r in ipairs(e.remove) do
                        assert(r.name==old.remove[j].name and r.keyword.localIdentifier==old.remove[j].keyword.localIdentifier,'Keyword identity changed')
                    end
                end
                for i,e in ipairs(fresh) do
                    for _,r in ipairs(e.remove) do e.photo:removeKeyword(r.keyword) end
                    if i%50==0 then progress:setPortionComplete(i,#fresh); Tasks.yield() end
                end
                ran=true
            end,{timeout=120})
            assert(ran and (result=='executed' or result==nil),'Retirement write did not execute')
            progress:setCaption('Verifying metadata')
            progress:setPortionComplete(0,#plan)
            for i,e in ipairs(plan) do
                local expected={}
                for k,v in pairs(e.before) do expected[k]=v end
                for _,r in ipairs(e.remove) do expected['keyword:'..prefix..r.name]=nil end
                assert(recovery.same(recovery.capture(e.photo),expected),'Retirement verification failed; inspect catalogue and journal')
                assert((e.photo:getFormattedMetadata('cameraModel') or '')==e.model,'Native camera model changed')
                if i%100==0 then progress:setPortionComplete(i,#plan); Tasks.yield() end
            end
            progress:setCaption('Finalizing recovery journal')
            recovery.finish(journal)
            progress:done()
            Dialogs.message('Camera keyword retirement verified',total..' assignments removed on '..#plan..' records. Recovery journal:\n'..journal.path,'info')
        end)
        end)
    end)
    if not ok then Dialogs.message('Camera keyword retirement failed',tostring(err),'critical') end
end)
