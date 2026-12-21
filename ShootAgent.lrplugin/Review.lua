local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local M={}
local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
local genrePolicy=dofile(Paths.child(_PLUGIN.path,'GenrePolicy.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local fields={'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','classifiedBatch','reviewIssueLedger'}
local function read(p)
    local r={}
    for _,k in ipairs(fields) do r[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
    return r
end
local function same(a,b)
    for _,k in ipairs(fields) do if a[k]~=b[k] then return false end end
    return true
end
local function lines(s)
    local out={}
    for line in s:gmatch('[^\r\n]+') do
        if line:match('%S') then out[#out+1]=line end
    end
    return out
end
local function pathParts(path)
    assert(#path<=512 and not path:find('[\r\n%z]') and not path:find('||',1,true)
        and path:sub(1,1)~='|' and path:sub(-1)~='|','Invalid proposed path')
    local parts={}
    for part in path:gmatch('[^|]+') do parts[#parts+1]=part end
    assert(#parts>=3 and (parts[1]=='~WHAT' or parts[1]=='~ATTRIBUTE' or (parts[1]=='~PHOTOGRAPHY' and parts[2]=='~Genre')),'Only subject, attribute and genre proposals supported')
    for i=2,#parts do
        local name=parts[i]
        assert(name:match('%S') and name~='~WHO' and name~='~Pets' and name~='~Relationship'
            and name~='~Occasion','Protected path')
    end
    assert(parts[#parts]:sub(1,1)~='~','Cannot assign an organisational keyword')
    return parts
end
local function validateTarget(path)
    assert(dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua')).assignable(path),'Retired or manually managed keyword')
    pathParts(path)
    if path:match('^~PHOTOGRAPHY|') then assert(genrePolicy.allowed(path),'Retired or invalid genre target') end
end
local function lookup(catalog,path)
    local parts=pathParts(path)
    local children=catalog:getKeywords()
    local parent
    for i,name in ipairs(parts) do
        local found
        for _,k in ipairs(children) do
            if k:getName():lower()==name:lower() then
                assert(not found and k:getName()==name,'Ambiguous or case-conflicting keyword: '..name)
                found=k
            end
        end
        if not found then
            assert(i==#parts,'Parent keyword does not exist: '..name)
            return nil,parent,name
        end
        assert(found:getAttributes().keywordType~='person','Protected person keyword')
        if i==#parts then return found,parent,name end
        parent=found
        children=found:getChildren()
    end
end
local function has(p,k)
    for _,v in ipairs(p:getRawMetadata('keywords') or {}) do
        if v.localIdentifier==k.localIdentifier then return true end
    end
    return false
end
local function writeGate(catalog,title,fn)
    local ran=false
    local result=catalog:withWriteAccessDo(title,function() fn(); ran=true end)
    assert(ran and (result=='executed' or result==nil),'Write gate did not execute')
end
local function textOf(p)
    return {title=p:getFormattedMetadata('title') or '',caption=p:getFormattedMetadata('caption') or ''}
end
local function cleanup(catalog,label)
    local plan,count={},0
    for _,p in ipairs(catalog:getTargetPhotos()) do
        local original=read(p)
        local text=textOf(p)
        local records=issues.load(p,original)
        local n=issues.closePlaceholders(records,text,os.date('%Y-%m-%d'))
        if n>0 then
            plan[#plan+1]={p=p,original=original,text=text,records=records}
            count=count+n
        end
    end
    if count==0 then Dialogs.message(label,'No safely identifiable obsolete placeholder reviews in the selection.','info'); return end
    if Dialogs.confirm(label..' — close obsolete reviews?',count..' obsolete placeholder warnings on '..#plan..' photographs. Current titles and captions will not change. Other issues remain open.','Close issues','Cancel')~='ok' then return end
    writeGate(catalog,'Close obsolete placeholder reviews',function()
        for _,e in ipairs(plan) do
            local t=textOf(e.p)
            assert(same(read(e.p),e.original) and t.title==e.text.title and t.caption==e.text.caption,'Metadata or review changed; retry')
        end
        for _,e in ipairs(plan) do issues.write(e.p,e.records) end
    end)
    for _,e in ipairs(plan) do
        assert(issues.read(e.p)==issues.pack(e.records),'Review cleanup verification failed')
        local expected=issues.summary(e.records)
        for _,k in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
            assert((e.p:getPropertyForPlugin(_PLUGIN,k) or '')==expected[k],'Review summary verification failed')
        end
    end
    -- Verified success is silent.
end
local suggestions=dofile(Paths.child(_PLUGIN.path,'ReviewSuggestions.lua'))
local function individual(catalog,label,explicit)
    local selected=explicit or catalog:getTargetPhotos()
    assert(#selected==1,'Select exactly one photograph for individual review')
    local p=selected[1]
    local original=read(p)
    local records=issues.load(p,original)
    local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
    local items,byKey={},{}
    local order=dofile(Paths.child(_PLUGIN.path,'ReviewOrder.lua'))
    for _,r in ipairs(order.open(records,original.classifiedBatch)) do
        local hint=r.proposed~='' and (r.incorrect~='' and ' — replacement proposed' or ' — keyword proposed') or ''
        items[#items+1]={title=tostring(#items+1)..' — '..r.category..hint,value=r.key}
        byKey[r.key]=r
    end
    if #items==0 then Dialogs.message(label,'No outstanding issues on this photograph.','info'); return end
    local Views=import 'LrView'
    local Binding=import 'LrBinding'
    local Context=import 'LrFunctionContext'
    local chosen,decision,textField,textOriginal,textReplacement,manualProposal,manualIncorrect,geoValues
    Context.callWithContext('Choose review issue and action',function(context)
        local props=Binding.makePropertyTable(context)
        local f=Views.osFactory()
        props.key=items[1].value
        props.detail=''
        props.proposal=''
        props.incorrect=''
        -- All menu entries remain stable; invalid actions are rejected before any write.
        local actions={
            {title='Approve keyword proposal / replacement',value='Approved'},
            {title='Decline proposal / retain existing metadata',value='Declined'},
            {title='Mark this issue manually resolved',value='Resolved'},
            {title='Apply edited keyword / location proposal',value='Edited'},
            {title='Replace title or caption with my wording',value='EditText'},
        }
        local function refresh()
            local r=byKey[props.key]
            if not r then return end
            local canApprove=r.proposed~='' and (not r.key:match('^legacy%-') or
                (r.category=='New keyword' and #lines(r.proposed)==1 and r.incorrect==''))
            if canApprove then canApprove=pcall(validateTarget,r.proposed) end
            local suggestion=suggestions.suggest(catalog,p,r)
            props.proposal=suggestion.proposed
            props.incorrect=suggestion.incorrect
            props.detail=copy.question(p,r)..'\n\n'..copy.guidance(r)
            if suggestion.alreadyAssigned then props.detail=props.detail..'\nSuggested keyword already directly assigned; confirm to close the issue without a duplicate assignment.' end
            if suggestion.notice and suggestion.notice~='' then props.detail=props.detail..'\n'..suggestion.notice end
            props.decision=(props.proposal~='' or suggestion.requiresEdit) and 'Edited' or 'Resolved'
        end
        props:addObserver('key',refresh)
        refresh()
        local result=Dialogs.presentModalDialog{
            title=label..' — individual review',
            contents=f:column{
                bind_to_object=props,spacing=f:control_spacing(),
                f:static_text{title=p:getFormattedMetadata('fileName') or ''},
                f:popup_menu{items=items,value=Views.bind('key'),width_in_chars=55},
                f:static_text{title=Views.bind('detail'),width_in_chars=65,height_in_lines=10},
                f:push_button{title='Show details',action=function()
                    Dialogs.message(p:getFormattedMetadata('fileName') or 'Review',copy.details(p,byKey[props.key]),'info')
                end},
                f:static_text{title='Proposed keyword path (editable):'},
                f:edit_field{value=Views.bind('proposal'),width_in_chars=65},
                f:static_text{title='Remove existing keyword path (optional):'},
                f:edit_field{value=Views.bind('incorrect'),width_in_chars=65},
                f:popup_menu{items=actions,value=Views.bind('decision'),width_in_chars=55},
                f:static_text{title='Only the selected issue will be closed. Other issues remain open.'},
            },actionVerb='Continue',
        }
        if result=='ok' then chosen=byKey[props.key]; decision=props.decision; manualProposal=props.proposal; manualIncorrect=props.incorrect end
    end)
    if decision=='Approved' and chosen then
        local suggestion=suggestions.suggest(catalog,p,chosen)
        if suggestion.proposed~=chosen.proposed or suggestion.incorrect~=chosen.incorrect or suggestion.requiresEdit then
            decision='Edited'
        end
    end
    if decision=='Edited' then
        assert(manualProposal and manualProposal~='','Choose a valid current keyword before applying this review')
        local suggestion=suggestions.suggest(catalog,p,chosen)
        if suggestion.requiresEdit and chosen.incorrect~='' and suggestion.incorrect=='' and manualIncorrect=='' then
            if Dialogs.confirm('Historical removal unresolved','The old removal path could not be matched to a directly assigned keyword. Apply the selected proposal without removing any keyword?','Apply addition only','Cancel')~='ok' then return end
        end
        suggestions.apply(catalog,p,original,records,chosen,manualProposal,manualIncorrect,read,same,writeGate,label)
        return
    end
    if decision=='Approved' then
        assert(chosen.proposed~='' and (not chosen.key:match('^legacy%-') or
            (chosen.category=='New keyword' and #lines(chosen.proposed)==1 and chosen.incorrect=='')),
            'This issue has no individually approvable keyword proposal')
    end
    if not decision then return end
    if decision=='EditText' then
        textField=assert(issues.placeholderField(chosen),'This issue does not identify a supported title or caption field')
        textOriginal=textOf(p)[textField]
        Context.callWithContext('Edit descriptive metadata',function(context)
            local props=Binding.makePropertyTable(context)
            local f=Views.osFactory()
            props.replacement=textOriginal
            local result=Dialogs.presentModalDialog{
                title=label..' — replace '..textField,
                contents=f:column{
                    bind_to_object=props,spacing=f:control_spacing(),
                    f:static_text{title='Current '..textField..': '..textOriginal,width_in_chars=65,height_in_lines=4},
                    f:edit_field{value=Views.bind('replacement'),width_in_chars=65,height_in_lines=6},
                },actionVerb='Replace',
            }
            if result=='ok' then textReplacement=props.replacement end
        end)
        if not textReplacement then return end
        assert(issues.isRealText(textField,textReplacement) and textReplacement~=textOriginal and #textReplacement<=(textField=='title' and 512 or 4096) and not textReplacement:find('%z'),'Enter valid replacement text')
    end
    assert(same(read(p),original),'Review changed during selection')
    local old,new,oldId,newId
    local create=false
    local oldAssigned,newAssigned=false,false
    local summary=decision..': '..chosen.category..'\n\n'..copy.question(p,chosen)
    if decision=='Approved' then
        validateTarget(chosen.proposed)
        new=lookup(catalog,chosen.proposed)
        create=not new
        newId=new and new.localIdentifier
        newAssigned=new and has(p,new) or false
        summary=summary..'\n\n'..(create and 'Create and assign: ' or 'Assign: ')..chosen.proposed
        if chosen.incorrect~='' then
            pathParts(chosen.incorrect)
            assert(chosen.incorrect~=chosen.proposed,'Replacement must differ from incorrect keyword')
            assert(chosen.incorrect:match('^[^|]+')==chosen.proposed:match('^[^|]+'),'Replacement must remain in same keyword root')
            old=assert(lookup(catalog,chosen.incorrect),'Incorrect keyword no longer exists; review manually')
            oldId=old.localIdentifier
            oldAssigned=has(p,old)
            assert(oldAssigned,'Incorrect keyword is not directly assigned; review manually')
            summary=summary..'\nRemove assignment: '..chosen.incorrect
        end
    elseif decision=='EditText' then
        summary=summary..'\n\nCurrent '..textField..': '..textOriginal..'\nReplacement: '..textReplacement
    else
        summary=summary..'\n\nNo keywords or descriptive metadata will change.'
    end
    if Dialogs.confirm(label..' — confirm individual decision?',summary,'Confirm','Cancel')~='ok' then return end
    local Files=import 'LrFileUtils'
    local UUID=import 'LrUUID'
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local folder=Dialogs.runOpenPanel{title='Choose review audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not folder then return end
        root=folder[1]
    end
    local function verify()
        assert(same(read(p),original),'Review changed since confirmation')
        if textField then assert(textOf(p)[textField]==textOriginal,'Text changed since confirmation') end
        if decision=='Approved' then
            local current=lookup(catalog,chosen.proposed)
            if newId then assert(current and current.localIdentifier==newId and has(p,current)==newAssigned,'Proposed keyword changed since confirmation')
            else assert(not current,'Proposed keyword appeared since confirmation; retry') end
            if oldId then
                local k=assert(lookup(catalog,chosen.incorrect),'Incorrect keyword disappeared')
                assert(k.localIdentifier==oldId and has(p,k),'Incorrect assignment changed since confirmation')
            end
        end
    end
    verify()
    local auditPath=Paths.child(root,'ReviewDecision-'..UUID.generateUUID()..'.csv')
    local file=assert(io.open(auditPath,'wb'))
    local function row(values)
        local out={}
        for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
        assert(file:write(table.concat(out,',')..'\r\n'))
    end
    row({'PhotoID','PhotoUUID','IssueKey','Decision','Category','Reason','ProposedKeyword','IncorrectKeyword','ProposedPreviouslyAssigned','IncorrectPreviouslyAssigned','CreateKeyword','PriorLedger','Date','TextField','OriginalText','ReplacementText'})
    row({p.localIdentifier,p:getRawMetadata('uuid'),chosen.key,decision,chosen.category,chosen.reason,chosen.proposed,chosen.incorrect,newAssigned,oldAssigned,create,original.reviewIssueLedger,os.date('%Y-%m-%d %H:%M:%S'),textField or '',textOriginal or '',textReplacement or ''})
    assert(file:close())
    local journal=recovery.prepare(root,{p},'Individual review decision')
    if create then
        writeGate(catalog,'Create approved review keyword',function()
            verify()
            local existing,parent,name=lookup(catalog,chosen.proposed)
            assert(not existing,'Proposed keyword already exists')
            assert(catalog:createKeyword(name,{},true,parent,false),'Keyword creation failed')
        end)
        new=assert(lookup(catalog,chosen.proposed),'New keyword not found after creation')
        newId=new.localIdentifier
    end
    writeGate(catalog,'Resolve individual Shoot Agent issue',function()
        recovery.verifyBefore(journal)
        verify()
        if decision=='Approved' then
            local k=assert(lookup(catalog,chosen.proposed),'Approved keyword missing')
            if not has(p,k) then p:addKeyword(k) end
            if oldId then p:removeKeyword(assert(lookup(catalog,chosen.incorrect))) end
        end
        if decision=='EditText' then
            p:setRawMetadata(textField,textReplacement)
            chosen.resolutionEvidence=(chosen.resolutionEvidence or '')..'\nHuman replacement of '..textField..': '..textReplacement
        end
        chosen.status=decision=='EditText' and 'Resolved' or decision
        chosen.decisionDate=os.date('%Y-%m-%d')
        issues.write(p,records)
    end)
    if textField then assert(textOf(p)[textField]==textReplacement,'Replacement text verification failed') end
    assert(issues.read(p)==issues.pack(records),'Review ledger verification failed')
    local expected=issues.summary(records)
    for _,k in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
        assert((p:getPropertyForPlugin(_PLUGIN,k) or '')==expected[k],'Review summary verification failed: '..k)
    end
    if decision=='Approved' then
        assert(has(p,assert(lookup(catalog,chosen.proposed))),'Approved assignment verification failed')
        if oldId then assert(not has(p,assert(lookup(catalog,chosen.incorrect))),'Incorrect assignment removal verification failed') end
    end
    local marker=assert(io.open(auditPath..'.applied','wb'))
    assert(marker:write('Verified individual decision\n')); assert(marker:close())
    recovery.finish(journal)
    dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,{p})
    -- Verified success is silent; audit and queue remain available.
end
function M.sharedEligible(issue)
    if issue.status~='Open' or issue.incorrect~='' or #lines(issue.proposed)~=1 then return false end
    if issue.key:match('^legacy%-') and (issue.category~='New keyword' or #lines(issue.reason)~=1) then return false end
    return pcall(validateTarget,issue.proposed)
end
-- Called inside the review session's existing task so the next photo
-- is never presented before write verification and index refresh finish.
function M.runNow(mode,explicit,snapshots,locationQuestion,issueKey)
        local label='Photo Shoot Agent (version unavailable)'
        local function perform()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            if mode=='queue' then
                local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
                local parent=layout.group(catalog,'Review')
                local name=parent and 'Outstanding Issues' or 'Photo Shoot Agent - Review Queue'
                local collection=layout.find(parent or catalog,name,false)
                if collection then
                    assert(collection:isSmartCollection(),'Review queue name conflict')
                else
                    if Dialogs.confirm(label..' — create review queue?',
                        'Create a Smart Collection for outstanding reviews. No photo metadata will change.',
                        'Create','Cancel')~='ok' then return end
                    writeGate(catalog,'Create Shoot Agent review queue',function()
                        assert(catalog:createSmartCollection(name,{
                            combine='intersect',
                            {criteria='sdktext:com.nikkh.lr-photo-shoot-agent.reviewStatus',operation='all',value='Review required'}
                        },parent,false),'Unable to create queue')
                    end)
                    collection=assert(layout.find(parent or catalog,name,false),'Review queue missing')
                end
                catalog:setActiveSources({collection})
                return
            end
            if explicit then
                assert(mode=='choosePlant' or mode=='leavePlant' or mode=='keepSpecies' or mode=='useSpecies' or mode=='chooseSpecies' or mode=='useLocation' or mode=='keepLocation' or mode=='location' or mode=='individual' or mode=='approve' or mode=='decline' or mode=='resolve','Invalid decision')
                for i,p in ipairs(explicit) do
                    assert(same(read(p),snapshots[i]),'Review changed. Reopen Review decisions.')
                end
            end
            if mode=='choosePlant' or mode=='keepSpecies' or mode=='useSpecies' or mode=='chooseSpecies' then
                assert(explicit and #explicit>0 and issueKey,'Select photos for identification')
                local entries={}
                for i,p in ipairs(explicit) do
                    local records=issues.load(p,snapshots[i])
                    local chosen
                    for _,issue in ipairs(records) do
                        if issue.key==issueKey and issue.status=='Open' then
                            assert(not chosen,'Ambiguous identification')
                            chosen=issue
                        end
                    end
                    assert(chosen,'Identification changed. Reopen Review decisions.')
                    entries[i]={photo=p,original=snapshots[i],records=records,chosen=chosen}
                end
                if mode=='choosePlant' then
                    return suggestions.plantIdentification(catalog,entries,read,same,writeGate,label)
                end
                return suggestions.species(catalog,entries,mode,read,same,writeGate,label)
            end
            local leavePlant=mode=='leavePlant'
            if leavePlant then
                assert(explicit and issueKey,'Select photos for the plant identification review')
                mode='resolve'
            end
            local keep=mode=='keepLocation'
            if keep then
                assert(explicit and #explicit==1 and locationQuestion,'Missing current location')
                mode='resolve'
            end
            if mode=='location' and explicit and #explicit>1 then
                local batch={}
                local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
                local question
                for i,p in ipairs(explicit) do
                    local records=issues.load(p,snapshots[i])
                    local chosen
                    for _,issue in ipairs(records) do
                        if issue.status=='Open' then
                            assert(not chosen and issue.key==issueKey and copy.isLocation(issue),'Review these photos separately.')
                            chosen=issue
                        end
                    end
                    assert(chosen,'Location review changed. Reopen Review decisions.')
                    local text=copy.question(p,chosen)
                    if question and text~=question then
                        Dialogs.message('Different location keywords','The locations no longer match. Reopen Review decisions to refresh the groups.','info')
                        return
                    end
                    question=text
                    batch[i]={photo=p,original=snapshots[i],records=records,chosen=chosen}
                end
                local first=batch[1]
                local proposal,old=suggestions.chooseLocation(catalog,first.photo,first.chosen,batch)
                if not proposal then return end
                return suggestions.apply(catalog,first.photo,first.original,first.records,first.chosen,
                    proposal,old,read,same,writeGate,label,batch)
            end
            if mode=='location' or mode=='useLocation' then
                assert(explicit and #explicit==1,'Choose one photograph')
                local p=explicit[1]
                local records=issues.load(p,snapshots[1])
                local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
                for _,issue in ipairs(records) do
                    if issue.status=='Open' and issue.key==issueKey and copy.isLocation(issue) then
                        local proposal,old
                        if mode=='useLocation' then
                            assert(copy.replacement(p,issue),'Location changed. Reopen the review.')
                            local s=suggestions.suggest(catalog,p,issue)
                            if s.requiresEdit or s.incorrect~=issue.incorrect or s.proposed~=issue.proposed then
                                Dialogs.message('Check the location','The keyword path could not be matched exactly. Choose the location from your catalogue.','info')
                                proposal,old=suggestions.chooseLocation(catalog,p,issue)
                            else
                                proposal,old=s.proposed,s.incorrect
                            end
                        else
                            proposal,old=suggestions.chooseLocation(catalog,p,issue)
                        end
                        if proposal then
                            suggestions.apply(catalog,p,snapshots[1],records,issue,proposal,old,read,same,writeGate,label)
                        end
                        return
                    end
                end
                error('Location review changed. Reopen Review decisions.')
            end
            if mode=='individual' then individual(catalog,label,explicit); return end
            if mode=='cleanup' then cleanup(catalog,label); return end
            local selected=explicit or catalog:getTargetPhotos()
            assert(#selected>0,'Select photographs first')
            local records={}
            local shared
            local common
            local eligible=M.sharedEligible
            for _,p in ipairs(selected) do
                local r=read(p)
                if r.reviewStatus=='Review required' then
                    local ledger=issues.load(p,r)
                    local candidates={}
                    if mode=='approve' or mode=='decline' then
                        for _,issue in ipairs(ledger) do
                            if eligible(issue) then candidates[issue.proposed]=true end
                        end
                        if not common then common=candidates
                        else for path in pairs(common) do if not candidates[path] then common[path]=nil end end end
                    end
                    records[#records+1]={photo=p,original=r,issues=ledger}
                end
            end
            if #records==0 then Dialogs.message(label,'No selected photos require review.','info'); return end
            assert(#records==#selected,'Select only photographs requiring review')
            if leavePlant then
                local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
                for _,record in ipairs(records) do
                    local open=0
                    for _,issue in ipairs(record.issues) do
                        if issue.status=='Open' then
                            open=open+1
                            assert(issue.key==issueKey and copy.plantIdentification(issue),'Plant identification question changed. Reopen Review decisions.')
                        end
                    end
                    assert(open==1,'Review the issues individually.')
                end
            end
            if mode=='approve' or mode=='decline' then
                local paths={}
                for path in pairs(common or {}) do paths[#paths+1]=path end
                table.sort(paths)
                assert(#paths>0,'No shared simple keyword proposal across selection')
                if #paths==1 then shared=paths[1]
                else
                    local Views=import 'LrView'
                    local Binding=import 'LrBinding'
                    local Context=import 'LrFunctionContext'
                    Context.callWithContext('Choose shared proposal',function(context)
                        local props=Binding.makePropertyTable(context)
                        local f=Views.osFactory()
                        local items={}
                        for _,path in ipairs(paths) do items[#items+1]={title=path,value=path} end
                        props.path=paths[1]
                        if Dialogs.presentModalDialog{title=label..' — shared proposal',
                            contents=f:column{bind_to_object=props,f:popup_menu{items=items,value=Views.bind('path'),width_in_chars=65}},
                            actionVerb='Continue'}=='ok' then shared=props.path end
                    end)
                    if not shared then return end
                end
            end
            local summary
            if mode=='approve' or mode=='decline' then
                validateTarget(shared)
                if mode=='approve' then
                    local existing=lookup(catalog,shared)
                    summary=(existing and 'Apply existing keyword: ' or 'Create and apply keyword: ')..shared..
                        '\n\nPhotographs: '..#records..'\nResolve matching keyword proposals only. Other issues remain open.'
                else
                    summary='Decline proposal: '..shared..'\n\nPhotographs: '..#records..
                        '\nClose matching proposals only, without adding a keyword.'
                end
            elseif mode=='resolve' then
                -- Explicit acknowledgement of ALL outstanding issues, not an automatic correction.
                summary='Mark ALL outstanding review issues resolved for '..#records..' selected photographs.\n\n'..
                    'Only use after checking and manually correcting every issue in the Metadata panel. No keywords will be created or removed.'
            else error('Unknown review operation') end
            local function checkLocation()
                if not locationQuestion then return end
                assert(explicit and mode=='resolve','Unexpected location action')
                local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
                for _,record in ipairs(records) do
                    local count=0
                    for _,issue in ipairs(record.issues) do
                        if issue.status=='Open' then
                            count=count+1
                            if keep then
                                assert(issue.key==issueKey and copy.replacement(record.photo,issue)
                                    and issue.incorrect==locationQuestion,'The location changed. Reopen Review decisions.')
                            else
                                assert(copy.quickLocation(record.photo,issue)==locationQuestion,
                                    'The location changed. Reopen Review decisions.')
                            end
                        end
                    end
                    assert(count==1,'Review the issues individually.')
                end
            end
            checkLocation()
            if not locationQuestion and not leavePlant and Dialogs.confirm(label..' — '..mode..' review?',summary,'Confirm','Cancel')~='ok' then return end
            local auditPath,journal
            if mode=='approve' or mode=='decline' then
                local Files=import 'LrFileUtils'
                local UUID=import 'LrUUID'
                local prefs=import 'LrPrefs'.prefsForPlugin()
                local root=prefs.batchRoot
                if type(root)~='string' or Files.exists(root)~='directory' then
                    local folder=Dialogs.runOpenPanel{title='Choose review audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                    if not folder then return end
                    root=folder[1]
                end
                local existing=lookup(catalog,shared)
                auditPath=Paths.child(root,'SharedReviewDecision-'..UUID.generateUUID()..'.csv')
                local file=assert(io.open(auditPath,'wb'))
                local function row(values)
                    local out={}
                    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
                    assert(file:write(table.concat(out,',')..'\r\n'))
                end
                row({'PhotoID','PhotoUUID','IssueKey','Decision','ProposedKeyword','PreviouslyAssigned','PriorLedger','Date'})
                for _,r in ipairs(records) do
                    assert(same(read(r.photo),r.original),'Review changed since confirmation')
                    r.previouslyAssigned=existing and has(r.photo,existing) or false
                    for _,issue in ipairs(r.issues) do
                        if eligible(issue) and issue.proposed==shared then
                            row({r.photo.localIdentifier,r.photo:getRawMetadata('uuid'),issue.key,mode,shared,r.previouslyAssigned,r.original.reviewIssueLedger,os.date('%Y-%m-%d %H:%M:%S')})
                        end
                    end
                end
                assert(file:close())
                local targets={}
                for _,r in ipairs(records) do targets[#targets+1]=r.photo end
                journal=recovery.prepare(root,targets,'Shared review '..mode)
            end
            -- Lightroom cannot expose a new keyword's attributes or localIdentifier
            -- until the write transaction that created it has committed.
            if mode=='approve' and not lookup(catalog,shared) then
                writeGate(catalog,'Create approved Shoot Agent keyword',function()
                    for _,r in ipairs(records) do
                        assert(same(read(r.photo),r.original),'Review changed since confirmation')
                    end
                    local existing,parent,name=lookup(catalog,shared)
                    if not existing then
                        assert(catalog:createKeyword(name,{},true,parent,false),'Keyword creation failed')
                    end
                    -- Do not inspect or assign the returned keyword here.
                end)
            end
            local approved
            if mode=='approve' then
                approved=assert(lookup(catalog,shared),'Approved keyword missing after creation')
            end
            writeGate(catalog,'Resolve Shoot Agent review',function()
                checkLocation()
                if journal then recovery.verifyBefore(journal) end
                for _,r in ipairs(records) do assert(same(read(r.photo),r.original),'Review changed since confirmation') end
                local k
                if mode=='approve' then
                    k=assert(lookup(catalog,shared),'Approved keyword no longer exists')
                    assert(k.localIdentifier==approved.localIdentifier,'Approved keyword changed since creation')
                end
                for _,r in ipairs(records) do
                    local p=r.photo
                    if k then assert(has(p,k)==r.previouslyAssigned,'Keyword assignment changed since audit') end
                    if k and not has(p,k) then p:addKeyword(k) end
                    local decision=mode=='approve' and 'Approved' or mode=='decline' and 'Declined' or 'Resolved'
                    if mode=='resolve' then issues.resolveAll(r.issues,decision,os.date('%Y-%m-%d'))
                    else
                        for _,issue in ipairs(r.issues) do
                            if eligible(issue) and issue.proposed==shared then
                                issue.status=decision
                                issue.decisionDate=os.date('%Y-%m-%d')
                            end
                        end
                    end
                    issues.write(p,r.issues)
                end
            end)
            local keyword
            if mode=='approve' then keyword=assert(lookup(catalog,shared),'Approved keyword missing after write') end
            for _,r in ipairs(records) do
                local now=read(r.photo)
                local expected=issues.summary(r.issues)
                for _,field in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
                    assert(now[field]==expected[field],'Review verification failed: '..field)
                end
                assert(now.classifiedBatch==r.original.classifiedBatch,'Batch marker changed')
                assert(issues.read(r.photo)==issues.pack(r.issues),'Review decision history verification failed')
                if keyword then assert(has(r.photo,keyword),'Keyword verification failed') end
            end
            if auditPath then
                local marker=assert(io.open(auditPath..'.applied','wb'))
                assert(marker:write('Verified shared decision\n')); assert(marker:close())
            end
            if journal then recovery.finish(journal) end
            dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,selected)
            return true
        end
        return perform()
end
function M.run(mode,explicit,snapshots)
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function() M.runNow(mode,explicit,snapshots) end)
        if not ok then Dialogs.message('Photo Shoot Agent — review operation failed',tostring(err),'critical') end
    end)
end
return M

