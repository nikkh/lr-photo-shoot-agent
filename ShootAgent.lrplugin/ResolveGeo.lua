local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Dialogs=import 'LrDialogs'
local function mod(n) return dofile(Paths.child(_PLUGIN.path,n..'.lua')) end
local journalPath
local function run(ctx)
    local plan=Paths.child(_PLUGIN.path,'PrivateGeoPlan.lua')
    if not Files.exists(plan) then Dialogs.message('No private plan','Use the private release containing your catalogue plan. No changes made.','info');return end
    local rows=dofile(plan)
    local engine=mod('GeoResolution')
    local recovery=mod('RecoveryJournal')
    local layout=mod('CollectionLayout')
    local csv=mod('Workload').csv
    local cat=import('LrApplication').activeCatalog()
    local f=import('LrView').osFactory()
    local bind=import('LrView').bind
    local props=import('LrBinding').makePropertyTable(ctx)
    local items={{title='Fill missing GPS only',value='fill'},{title='Correct location keywords and fill listed blanks',value='move'},
        {title='Replace listed suspect GPS only',value='repair'},{title='Confirm reconciled location reviews only',value='review'}}
    local countsByMode={}
    local seen,groups,counts={},{},{}
    for _,r in ipairs(rows) do
        engine.validate(r)
        countsByMode[r.mode]=(countsByMode[r.mode] or 0)+1
        local key=r.mode..' / '..r.label
        if not counts[key] then groups[#groups+1]=key;counts[key]=0 end
        counts[key]=counts[key]+1
        assert(not seen[r.id],'Repeated photo in plan');seen[r.id]=true
    end
    items[#items+1]={title='Repair confirmed GPS and listed locations',value='correct'}
    local available={}
    for _,item in ipairs(items) do
        if countsByMode[item.value] then available[#available+1]=item end
    end
    items=available
    table.sort(groups)
    for _,key in ipairs(groups) do items[#items+1]={title=key..' ('..counts[key]..')',value=key} end
    props.mode=items[1].value;props.selected=false;props.audit=true;props.single=true
    if Dialogs.presentModalDialog{title='Resolve geographic evidence',contents=f:column{bind_to_object=props,
        f:static_text{title='Choose an operation or scroll down to a specific group.'},
        f:popup_menu{items=items,value=bind('mode'),width_in_chars=56},
        f:checkbox{title='Only explicitly selected photos',value=bind('selected')},
        f:checkbox{title='Read-only check (report all matches, no Apply button)',value=bind('audit')},
        f:checkbox{title='Limit Apply to the first eligible photo',value=bind('single')}},
        actionVerb='Preview'}~='ok' then return end
    local dest=Dialogs.runOpenPanel{title='Choose private folder for preview and recovery files',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
    if not dest then return end
    local mode=props.mode:match('^%a+')
    local previewIndex=(mode=='move' or mode=='correct') and engine.moveIndex(cat)
    local photos={}
    if props.selected then assert(cat:getTargetPhoto(),'Select photographs first') end
    for _,p in ipairs(props.selected and cat:getTargetPhotos() or cat:getAllPhotos()) do photos[tostring(p.localIdentifier)]=p end
    local progress=import('LrProgressScope'){title='Checking geographic evidence',functionContext=ctx}
    progress:setCancelable(true)
    local path=Paths.child(dest[1],'GeoPreview-'..import('LrUUID').generateUUID()..'.csv')
    local stream=assert(io.open(path,'wb'))
    ctx:addCleanupHandler(function() if stream then stream:close() end end)
    local header={'Status','PhotoID','Filename','Capture','Group','Source','OldGPS','NewGPS','CurrentPath','NewPath','ReviewKey','ReviewReason','Proposed','Obsolete','PhotoTitle','ActualGPS','ActualReference','ActualStatus','ActualEvidence'}
    assert(stream:write(csv(header,#header)))
    local targets,work={},{}
    local skipped=0
    for i,r in ipairs(rows) do
        if i%50==1 then
            progress:setPortionComplete(i-1,#rows);Tasks.yield()
            if progress:isCanceled() then return end
        end
        local p=photos[r.id]
        if (r.mode==props.mode or r.mode..' / '..r.label==props.mode) and (p or not props.selected) then
            local ok,why=engine.check(p,r)
            local actual,assigned,status,evidence=engine.observed(p)
            if ok and not props.audit and props.single and #work>0 then ok=nil;why='Outside single-photo test' end
            if ok and r.target then engine.preflight(previewIndex,r) end
            if ok then targets[#targets+1]=p;work[#work+1]=r else skipped=skipped+1 end
            assert(stream:write(csv({ok and 'Proposed' or why,r.id,r.file,r.iso,r.label,r.source,r.old,r.gps or '',r.path,r.target or '',r.key or '',r.reason or '',r.add or '',r.remove or '',r.description or '',actual,assigned,status,evidence},#header)))
        end
    end
    assert(stream:close());stream=nil
    progress:done()
    local moves={}
    for _,r in ipairs(work) do if r.target then moves[#moves+1]=r end end
    local detail=''
    if mode=='correct' then
        detail=' GPS replacements: '..#work..'. Location keyword changes: '..#moves..'. Reviews stay open.'
    end
    if props.audit or #work==0 then
        Dialogs.message('Read-only geographic report',#work..' proposed. '..skipped..' skipped.'..detail..' No catalogue changes. Finder will show the CSV after OK.\n'..path,'info')
        import('LrShell').revealInShell(path)
        return
    end
    local msg=#work..' proposed. '..skipped..' skipped.'..detail..' Review the CSV before applying. To use a subset cancel and rerun with selected photos.\n'..path
    Dialogs.message('Preview ready',msg..'\nFinder will show the CSV after OK. Return to Lightroom to apply or cancel.','info')
    import('LrShell').revealInShell(path)
    local labels={correct='Overwrite matching GPS and change listed location keywords',fill='Assign approximate GPS to empty fields',move='Replace listed location keywords and fill listed GPS blanks',repair='Overwrite listed matching GPS with approximate positions',review='Close listed location issues based on current keyword assignments'}
    local label=labels[mode]
    if mode=='review' then
        msg=msg..'\nConfirm the current location for each proposed photo. Only the listed issues will close. GPS and keywords stay unchanged.'
        if #work==1 then
            local r=work[1]
            msg=msg..'\n'..r.file..' — '..(r.description or '')..'\nKeep: '..r.path..'\nOriginal issue: '..r.reason
        end
    end
    local paths=#moves>0 and engine.missing(previewIndex,moves) or {}
    if #paths>0 then
        msg=msg..'\nApply creates '..#paths..' location keywords before updating photos. Empty keywords may remain after a failure or restore.'
    end
    if Dialogs.confirm(label..'?',msg..'\nKeep a catalogue backup. The CSV is a preview and edits to it are ignored.','Apply '..#work,'Cancel')~='ok' then return end
    local saving=import('LrProgressScope'){title=label,functionContext=ctx}
    saving:setCancelable(false)
    journalPath=nil
    local journal=recovery.prepare(dest[1],targets,label)
    journalPath=journal.path
    local changed=0
    local expectedReviews={}
    local attempted=false
    local step='Preparing location keywords'
    local function stage(s) step=s end
    local success,problem=Tasks.pcall(function()
        engine.stage(cat,paths,function() recovery.verifyBefore(journal) end,stage)
        step='Rechecking catalogue before photo changes'
        layout.gate(cat,label,function()
            recovery.verifyBefore(journal)
            local index=#moves>0 and engine.moveIndex(cat) or {}
            for i,r in ipairs(work) do
                assert(engine.check(targets[i],r))
                if r.target then
                    engine.preflight(index,r)
                    assert(index[r.target],'Location unavailable: '..r.target)
                end
            end
            for i,r in ipairs(work) do
                attempted=true
                local prefix='Photo '..r.id..' ('..i..'/'..#work..') '
                step=prefix..'checking eligibility'
                expectedReviews[i]=engine.write(targets[i],r,index,cat,function(s) step=prefix..s end)
                step=prefix..'finishing write'
                changed=i
                if i%20==0 then saving:setPortionComplete(i,#work) end
            end
        end)
        Tasks.yield()
        for i,r in ipairs(work) do
            step='Verifying photo '..r.id
            engine.verifyReview(targets[i],r,expectedReviews[i])
            engine.verifyMove(targets[i],r)
            engine.verifyGPS(targets[i],r)
        end
    end)
    if not success then problem=step..' — '..tostring(problem) end
    if not success and not attempted then error('No photos written. '..problem) end
    if not success then
        local any=false
        for _,e in ipairs(journal.records) do if not recovery.same(recovery.capture(e.photo),e.before) then any=true;break end end
        if not any then error('No tracked photo changes detected. '..problem) end
    end
    recovery.finish(journal)
    if not success then error('Check for partial changes. '..tostring(problem)) end
    saving:done()
    Dialogs.message('Geographic resolution complete',changed..' verified. Keep the journal and both companion files.\n'..journal.path,'info')
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() import('LrFunctionContext').callWithContext('Resolve geographic evidence',run) end)
    if not ok then Dialogs.message('Geographic resolution stopped',tostring(err)..(journalPath and '\nInspect journal and catalogue before retrying.\n'..journalPath or ''),'critical') end
end)
