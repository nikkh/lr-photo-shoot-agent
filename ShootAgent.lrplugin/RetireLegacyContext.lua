local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local prefs=import 'LrPrefs'.prefsForPlugin()
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local mappings={
    {'~PHOTOGRAPHY|~Purpose|Christmas','~CONTEXT|~Occasion|Christmas'},
    {'~PHOTOGRAPHY|~Purpose|Concerts','~CONTEXT|~Activity|Concert'},
    {'~PHOTOGRAPHY|~Purpose|Day trips','~CONTEXT|~Activity|Day trip'},
    {'~PHOTOGRAPHY|~Purpose|Family gatherings','~CONTEXT|~Activity|Family gathering'},
    {'~PHOTOGRAPHY|~Purpose|Short breaks','~CONTEXT|~Activity|Short break'},
    {'~PHOTOGRAPHY|~Purpose|Family Birthdays','~CONTEXT|~Occasion|Birthday'},
    {'~PHOTOGRAPHY|~Purpose|Other Birthdays','~CONTEXT|~Occasion|Birthday'},
    {'~PHOTOGRAPHY|~Purpose|Holiday Snaps','~CONTEXT|~Activity|Holiday'},
}
-- Conservative: any keyword rule containing the legacy leaf blocks removal,
-- even if it may actually refer to its replacement.
local function dependencies(catalog)
    local blocked={}
    local function walk(parent)
        for _,c in ipairs(parent:getChildCollections()) do
            if c:isSmartCollection() then
                local d=c:getSearchDescription()
                assert(type(d)=='table','Unable to inspect Smart Collection: '..c:getName())
                local function check(v,depth)
                    assert(depth<40,'Unexpected rule nesting')
                    if type(v)~='table' then return end
                    if type(v.criteria)=='string' then
                        local criterion=v.criteria:lower()
                        if criterion=='keywords' or criterion:find('keyword',1,true) or criterion=='all' or criterion=='text' then
                            local op=tostring(v.operation or '')
                            local value=type(v.value)=='string' and v.value:lower() or ''
                            local empty=op=='empty' or op=='notEmpty'
                            -- Every affected photo retains a directly assigned replacement.
                            local reviewedPurpose=criterion=='keywords' and c:getName()=='No Purpose' and op=='noneOf' and value=='purpose'
                            if not empty and not reviewedPurpose then
                                for i,m in ipairs(mappings) do
                                    local source=m[1]:lower()
                                    local relevant=false
                                    if value=='' or criterion~='keywords' then relevant=true
                                    else
                                        -- Whole operand words; do not match a substring such as
                                        -- "shot" in "record shot" against "candid shot".
                                        local padded=' '..source:gsub('[^%w~]+',' ')..' '
                                        local phrase=' '..value:gsub('[^%w~]+',' ')..' '
                                        if padded:find(phrase,1,true) then relevant=true end
                                        -- Lightroom any/noneOf can match individual words.
                                        -- A shared word warrants review except the audited
                                        -- record-shot rule: candid shot retains "Candid",
                                        -- so conservatively treat that case separately below.
                                        if op~='any' and op~='noneOf' and op~='all' and op~='contains' and op~='notContains' then relevant=true end
                                    end
                                    -- The audit establishes record shot as an existing workflow
                                    -- term, but a shared token can still affect any/noneOf.
                                    if value~='' and (op=='any' or op=='noneOf') then
                                        for token in value:gmatch('[%w~]+') do
                                            if source:find(token,1,true) then relevant=true end
                                        end
                                    end
                                    if relevant then blocked[i]=c:getName()..' (potential keyword dependency: '..value..')' end
                                end
                            end
                        end
                    end
                    for _,x in pairs(v) do if type(x)=='table' then check(x,depth+1) end end
                end
                check(d,0)
            end
        end
        for _,s in ipairs(parent:getChildCollectionSets()) do walk(s) end
    end
    walk(catalog)
    return blocked
end
local function build(catalog,progress)
    local index=recovery.keywordIndex(catalog)
    local blocked=dependencies(catalog)
    local candidates,counts={},{}
    for i,m in ipairs(mappings) do
        local src,dst=index[m[1]],index[m[2]]
        counts[i]=0
        if src and dst and not blocked[i] then
            if #src:getChildren()>0 then blocked[i]='Source has children'
            elseif src:getAttributes().includeOnExport~=true or dst:getAttributes().includeOnExport~=false then blocked[i]='Unexpected export flags; review manually'
            else candidates[i]={src=src,dst=dst} end
        end
    end
    local plan,total={},0
    local photos=catalog:getAllPhotos()
    for i,p in ipairs(photos) do
        assert(not progress or not progress:isCanceled(),'Cancelled')
        local present={}
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do present[k.localIdentifier]=true end
        local remove={}
        for n,c in pairs(candidates) do
            if present[c.src.localIdentifier] and present[c.dst.localIdentifier] then
                remove[#remove+1]={mapping=n,src=c.src,dst=c.dst}
                counts[n]=counts[n]+1; total=total+1
            end
        end
        if #remove>0 then
            table.sort(remove,function(a,b) return a.mapping<b.mapping end)
            plan[#plan+1]={photo=p,remove=remove,before=recovery.capture(p)}
        end
        if progress and i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    table.sort(plan,function(a,b) return a.before.id<b.before.id end)
    return plan,total,counts,blocked
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Legacy context retirement',function()
        Context.callWithContext('Retire redundant legacy context',function(context)
            local catalog=App.activeCatalog()
            local progress=Progress{title='Checking legacy assignments and collection dependencies',functionContext=context}
            progress:setCancelable(true)
            local plan,total,counts,blocked=build(catalog,progress)
            progress:done()
            local lines={}
            for i,m in ipairs(mappings) do
                lines[#lines+1]=m[1]..': '..counts[i]..(blocked[i] and (' — blocked: '..blocked[i]) or '')
            end
            local summary=total..' redundant assignments on '..#plan..' photographs.\n\n'..table.concat(lines,'\n')..
                '\n\nOnly direct source assignments with a direct replacement will be removed. No keyword definitions will be deleted. Legacy context keywords will no longer appear in future exported keyword metadata. The No Purpose diagnostic may gain photographs; no purpose will be inferred.'
            if total==0 then Dialogs.message('Legacy context retirement',summary,'info'); return end
            if Dialogs.confirm('Retire redundant legacy context?',summary,'Remove','Cancel')~='ok' then return end
            local root=prefs.batchRoot
            if type(root)~='string' or Files.exists(root)~='directory' then
                local chosen=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not chosen then return end
                root=chosen[1]
            end
            progress=Progress{title='Retiring legacy context — preparing recovery journal',functionContext=context}
            progress:setCancelable(false)
            local targets={}
            for _,e in ipairs(plan) do targets[#targets+1]=e.photo end
            local journal=recovery.prepare(root,targets,'Retire redundant legacy context')
            progress:setCaption('Revalidating and removing assignments')
            local ran=false
            local result=catalog:withWriteAccessDo('Retire redundant legacy context',function()
                recovery.verifyBefore(journal)
                local fresh,n=build(catalog,nil)
                assert(n==total and #fresh==#plan,'Removal plan changed; retry')
                for i,e in ipairs(fresh) do
                    local old=plan[i]
                    assert(recovery.same(e.before,old.before) and #e.remove==#old.remove,'Removal plan changed')
                    for j,r in ipairs(e.remove) do
                        local o=old.remove[j]
                        assert(r.mapping==o.mapping and r.src.localIdentifier==o.src.localIdentifier and r.dst.localIdentifier==o.dst.localIdentifier,'Mapping changed')
                    end
                end
                for i,e in ipairs(fresh) do
                    for _,r in ipairs(e.remove) do e.photo:removeKeyword(r.src) end
                    if i%50==0 then progress:setPortionComplete(i,#fresh); Tasks.yield() end
                end
                ran=true
            end)
            assert(ran and (result=='executed' or result==nil),'Removal did not execute')
            progress:setCaption('Verifying metadata')
            progress:setPortionComplete(0,#plan)
            for i,e in ipairs(plan) do
                local expected={}
                for k,v in pairs(e.before) do expected[k]=v end
                for _,r in ipairs(e.remove) do expected['keyword:'..mappings[r.mapping][1]]=nil end
                assert(recovery.same(recovery.capture(e.photo),expected),'Removal verification failed; retain journal and inspect catalogue')
                if i%50==0 then progress:setPortionComplete(i,#plan); Tasks.yield() end
            end
            progress:setCaption('Finalizing recovery journal')
            recovery.finish(journal)
            progress:done()
            Dialogs.message('Legacy context retirement verified',total..' assignments removed. Recovery journal:\n'..journal.path,'info')
        end)
        end)
    end)
    if not ok then Dialogs.message('Legacy context retirement failed',tostring(err),'critical') end
end)
