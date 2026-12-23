local Paths=import 'LrPathUtils'
local Dialogs=import 'LrDialogs'
local M={}
local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua'))
local reviewPath=dofile(Paths.child(_PLUGIN.path,'ReviewPath.lua'))
local function allowed(path)
    local root=path:match('^([^|]+)|')
    if not ({['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true})[root] then return false end
    if #path>512 or path:find('[%c]') or path:find('||',1,true) or path:sub(-1)=='|' then return false end
    for part in path:gmatch('[^|]+') do
        local n=part:lower()
        if n=='~who' or n=='~pets' or n=='~relationship' or n=='~project' or (root=='~WHAT' and n=='~occasion') or part~=part:match('^%s*(.-)%s*$') or #part>100 then return false end
    end
    return path:match('[^|]+$'):sub(1,1)~='~' and policy.assignable(path)
end
local function index(catalog)
    local out={}
    local function walk(k,parent,root)
        local name=k:getName()
        local n=name:lower()
        root=root or name
        if n=='~who' or n=='~pets' or n=='~relationship' or n=='~project' or (root=='~WHAT' and n=='~occasion') or k:getAttributes().keywordType=='person' then return end
        local path=parent and parent..'|'..name or name
        assert(not out[path],'Ambiguous keyword path')
        out[path]=k
        for _,c in ipairs(k:getChildren()) do walk(c,path,root) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k,nil) end
    return out
end
local function assigned(p,k)
    for _,v in ipairs(p:getRawMetadata('keywords') or {}) do if v.localIdentifier==k.localIdentifier then return true end end
    return false
end
local function unique(idx,leaf,root)
    local found
    for path in pairs(idx) do
        if allowed(path) and path:sub(1,#root+1)==root..'|' and path:match('[^|]+$'):lower()==leaf:lower() then
            if found then return nil end
            found=path
        end
    end
    return found
end
function M.suggest(catalog,p,r)
    local idx=index(catalog)
    if r.proposed~='' then
        local proposed,note=reviewPath.resolve(r.proposed,idx,allowed,function() return true end,true)
        local incorrect,oldNote=reviewPath.resolve(r.incorrect,idx,allowed,function(k) return assigned(p,k) end,false)
        local notes={}
        if note then notes[#notes+1]=note end
        if oldNote then notes[#notes+1]='Original removal: '..oldNote end
        local blocked=proposed=='' or (r.incorrect~='' and incorrect=='') or (proposed~='' and proposed==incorrect)
        if blocked then
            notes[#notes+1]='Check the original proposal and removal before applying any correction.'
        end
        return {proposed=proposed,incorrect=incorrect,notice=table.concat(notes,'\n'),requiresEdit=blocked,
            alreadyAssigned=proposed~='' and idx[proposed] and assigned(p,idx[proposed]) or false}
    end
    local a,b=r.reason:match('Existing locality keyword (.-) appears to be a misspelling of (.-);')
    local old,new
    if a then
        old=unique(idx,a,'~WHERE')
        if old and assigned(p,idx[old]) then new=unique(idx,b,'~WHERE') or old:match('^(.*)|')..'|'..b end
    else
        a,b=r.reason:match('Existing (.-) keyword conflicts with (.-) wording in filename')
        if a then old=unique(idx,a,'~WHERE'); new=unique(idx,b,'~WHERE')
        else
            a,b=r.reason:match('existing (.-) keyword should be replaced by a (.-) classification')
            if a then
                old=unique(idx,a,'~WHAT')
                if old then new=unique(idx,b,'~WHAT') or old:match('^(.*)|')..'|'..b end
                -- Former use may coexist with current structural description.
                old=nil
            else
                b=r.reason:match('resembles an? ([%a%- ]+),')
                if b then new=unique(idx,b,'~WHAT') end
            end
        end
    end
    -- Species suggestions must be biological subjects, not descriptive words.
    -- Extract the identification clause before looking for an existing path.
    if r.category=='Species identification' then
        local function biological(path)
            local lower=path:lower()
            return lower:match('^~what|~living things|~plants|') or lower:match('^~what|~living things|~animals|') or lower:match('^~what|~living things|~fungi|')
        end
        if new and not biological(new) then new=nil end
        local reason=r.reason:lower()
        local candidate
        for _,marker in ipairs({'such as ','may be ','resembles ','possibly ','possible ','likely ','could be '}) do
            local at=reason:find(marker,1,true)
            if at then
                candidate=reason:sub(at+#marker):match('^[^;,%.]+')
                if candidate then
                    candidate=candidate:gsub('^an?%s+',''):match('^%s*(.-)%s*$')
                    break
                end
            end
        end
        if candidate and candidate~='' then
            local hits={}
            for path,k in pairs(idx) do
                if allowed(path) and biological(path) then
                    local names={k:getName()}
                    for _,alias in ipairs(k:getSynonyms() or {}) do names[#names+1]=alias end
                    for _,name in ipairs(names) do
                        if name:lower()==candidate then hits[path]=true end
                    end
                end
            end
            local first=next(hits)
            if first and not next(hits,first) then new=first
            elseif not first then
                -- A missing species needs an explicit human-confirmed placement.
                -- Offer a new leaf under a unique directly assigned biological parent.
                local parents={}
                for path,k in pairs(idx) do
                    if biological(path) and allowed(path) and assigned(p,k) and #k:getChildren()>0 then parents[#parents+1]=path end
                end
                if #parents==1 and #candidate<=80 and candidate:match('^[%a][%a%s%-]+$') then
                    local proposed=parents[1]..'|'..candidate:sub(1,1):upper()..candidate:sub(2)
                    if allowed(proposed) then new=proposed end
                end
            end
        end
    end
    -- Legacy former-use prose can suggest the characteristic, but must not
    -- recreate a compound subject. A specific subject may need separate review.
    if r.category=='Metadata conflict' and not new then
        local reason=r.reason:lower()
        local former=reason:match('former%s+([^.;]+)')
        local characteristic='~ATTRIBUTE|~Characteristic|former use'
        if former and idx[characteristic] and not assigned(p,idx[characteristic]) then
            new=characteristic; old=nil
        end
    end
    if old and not assigned(p,idx[old]) then old=nil end
    return {proposed=new or '',incorrect=old or '',alreadyAssigned=new and idx[new] and assigned(p,idx[new]) or false}
end
local function locationKeys(p,paths)
    local names={}
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        local path=paths[k.localIdentifier]
        if path then names[#names+1]=path end
    end
    table.sort(names)
    return table.concat(names,'\n')
end
local function locationIndex(idx)
    local paths={}
    for path,k in pairs(idx) do
        if path:match('^~WHERE|') then paths[k.localIdentifier]=path end
    end
    return paths
end
function M.chooseCatalogueLocation(catalog,photos)
    local picker=dofile(Paths.child(_PLUGIN.path,'LocationPicker.lua'))
    return picker.choose(photos[1],{key='catalogue-location'},index(catalog),allowed,
        function() return false end,#photos,'Choose a catalogue location')
end
function M.chooseLocation(catalog,p,issue,batch)
    local picker=dofile(Paths.child(_PLUGIN.path,'LocationPicker.lua'))
    local idx=index(catalog)
    if batch then
        local paths=locationIndex(idx)
        local common=locationKeys(p,paths)
        for _,entry in ipairs(batch) do
            entry.locations=locationKeys(entry.photo,paths)
            if entry.locations~=common then
                Dialogs.message('Different location keywords','Mark photos with the same current location and try again. No changes made.','info')
                return
            end
        end
    end
    return picker.choose(p,issue,idx,allowed,assigned,batch and #batch)
end
local function pickSpecies(idx,spec)
    local V=import 'LrView'
    local f,bind=V.osFactory(),V.bind
    local search=dofile(Paths.child(_PLUGIN.path,'LocationPicker.lua'))
    local items,known={},{}
    for path in pairs(idx) do
        local parent,name=path:match('^(.*)|([^|]+)$')
        if parent==spec.parent and allowed(path) then
            known[name:lower()]=path
            if name~=spec.old then items[#items+1]={title=name,value=path} end
        end
    end
    table.sort(items,function(a,b)return a.title:lower()<b.title:lower() end)
    local target
    import('LrFunctionContext').callWithContext('Choose species',function(ctx)
        local v=import('LrBinding').makePropertyTable(ctx)
        v.query=''
        local function filter()
            local rows,exact=search.matches(items,v.query)
            local choice=exact or (#rows==1 and rows[1].value or '')
            local name=v.query:match('^%s*(.-)%s*$')
            if name~='' and not known[name:lower()] and not name:find('[|%c]') and name:sub(1,1)~='~' and #name<=100 then
                rows[#rows+1]={title='Add “'..name..'” as a new keyword',value=spec.parent..'|'..name}
            end
            if choice=='' then table.insert(rows,1,{title='Choose a species',value=''}) end
            v.results=rows;v.choice=choice
        end
        v:addObserver('query',filter);filter()
        local content=f:column{bind_to_object=v,spacing=f:control_spacing(),
            f:static_text{title='Replace '..spec.old..' under '..spec.parent:match('[^|]+$'),font='<system/bold>'},
            f:static_text{title='Search existing names or type a new name and select Add in the list.',width=480,height_in_lines=2},
            f:edit_field{value=bind('query'),immediate=true,width=480},
            f:popup_menu{items=bind('results'),value=bind('choice'),width=480}}
        while Dialogs.presentModalDialog{title='Specify different species',contents=content,actionVerb='Review change'}=='ok' do
            for _,item in ipairs(v.results) do
                if item.value~='' and item.value==v.choice then target=v.choice;return end
            end
            Dialogs.message('Choose a species','Select a name from the list first.','info')
        end
    end)
    return target
end
function M.species(catalog,entries,mode,read,same,gate,label)
    local first=entries[1]
    local issue=first.chosen
    local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
    local spec=assert(copy.species(first.photo,issue),'Species changed. Reopen Review decisions.')
    for _,entry in ipairs(entries) do
        local r=entry.chosen
        assert(r.incorrect==issue.incorrect and r.proposed==issue.proposed and copy.species(entry.photo,r),'Different species decisions')
    end
    local keep=mode=='keepSpecies'
    local target=keep and issue.incorrect or issue.proposed
    if mode=='chooseSpecies' then
        target=pickSpecies(index(catalog),spec)
        if not target then return end
    end
    return M.apply(catalog,first.photo,first.original,first.records,issue,target,keep and '' or issue.incorrect,
        read,same,gate,label,entries,mode)
end
function M.plantIdentification(catalog,entries,read,same,gate,label)
    local first=entries[1]
    local issue=first.chosen
    local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
    for _,entry in ipairs(entries) do
        assert(copy.plantIdentification(entry.chosen) and entry.chosen.reason==issue.reason,'Different plant questions. Reopen Review decisions.')
    end

    local plants='~WHAT|~Living Things|~Plants'
    local idx=index(catalog)
    local search=dofile(Paths.child(_PLUGIN.path,'LocationPicker.lua'))
    local items,known={},{}
    for path in pairs(idx) do
        if path==plants or path:sub(1,#plants+1)==plants..'|' then
            local name=path==plants and 'Plants' or path:sub(#plants+2):gsub('|','  ›  ')
            items[#items+1]={title=name,value=path}
            known[path:lower()]=path
        end
    end
    table.sort(items,function(a,b)return a.title:lower()<b.title:lower() end)
    local V=import 'LrView'
    local f,bind=V.osFactory(),V.bind
    local target
    import('LrFunctionContext').callWithContext('Choose plant',function(ctx)
        local v=import('LrBinding').makePropertyTable(ctx)
        v.query='';v.create=false;v.child=''
        local function filter()
            local results,exact=search.matches(items,v.query)
            v.choice=exact or (#results==1 and results[1].value) or ''
            if v.choice=='' then table.insert(results,1,{title='Select a plant or parent',value=''}) end
            v.results=results
        end
        v:addObserver('query',filter);filter()
        local title=#entries==1 and 'Choose a plant for this photo' or ('Choose one plant for '..#entries..' photos')
        local content=f:column{bind_to_object=v,spacing=f:control_spacing(),
            f:static_text{title=title,font='<system/bold>'},
            f:static_text{title='Search by plant name. To add a new keyword, select its parent first.',width=480,height_in_lines=2},
            f:edit_field{value=bind('query'),immediate=true,width=480},
            f:popup_menu{items=bind('results'),value=bind('choice'),width=480},
            f:checkbox{title='Add a new plant under the selected keyword',value=bind('create')},
            f:edit_field{value=bind('child'),enabled=bind('create'),immediate=true,width=480}}
        while Dialogs.presentModalDialog{title='Choose plant',contents=content,actionVerb='Review change'}=='ok' do
            for _,item in ipairs(v.results) do
                if item.value~='' and item.value==v.choice then
                    local path=item.value
                    if v.create then
                        local child=v.child:match('^%s*(.-)%s*$')
                        if child=='' or child:find('[|%c]') or child:sub(1,1)=='~' then break end
                        path=path..'|'..child
                        path=known[path:lower()] or path
                    end
                    if allowed(path) then target=path;return end
                    break
                end
            end
            Dialogs.message('Check the plant keyword','Select an existing plant or a parent and enter one new plant name.','info')
        end
    end)
    if not target then return end
    return M.apply(catalog,first.photo,first.original,first.records,issue,target,'',read,same,gate,label,entries,'choosePlant')
end
function M.apply(catalog,p,original,records,chosen,proposal,incorrect,read,same,gate,label,batch,keywordMode)
    assert(allowed(proposal),'Invalid or protected proposed path')
    local idx=index(catalog)
    local old=incorrect~='' and assert(idx[incorrect],'Incorrect keyword missing') or nil
    if old then
        assert(allowed(incorrect) and incorrect~=proposal and incorrect:match('^[^|]+')==proposal:match('^[^|]+') and assigned(p,old),'Invalid replacement')
    end
    local geo=proposal:match('^~WHERE|')~=nil
    local entries=batch or {{photo=p,original=original,records=records,chosen=chosen}}
    local photos,mixed={},{}
    local approximate=false
    local values,prior
    local keeping=keywordMode=='keepSpecies'
    assert(not batch or geo or keywordMode,'Unsupported shared correction')
    if keeping then assert(idx[proposal],'Current species missing') end
    for i,entry in ipairs(entries) do
        local photo=entry.photo
        photos[i]=photo
        if geo then
            entry.prior=location.read(photo)
            prior=prior or entry.prior
            for _,k in ipairs(location.fields) do
                if prior[k]~=entry.prior[k] then mixed[k]=true end
            end
            if photo:getPropertyForPlugin(_PLUGIN,'gpsStatus')=='Approximate GPS' then approximate=true end
        end
    end
    local function checkEntries(live)
        local paths=batch and geo and locationIndex(live)
        for _,entry in ipairs(entries) do
            local photo=entry.photo
            assert(same(read(photo),entry.original),'Review changed')
            if geo then assert(location.same(location.read(photo),entry.prior),'Native location changed') end
            if keeping then
                assert(live[proposal] and live[proposal].localIdentifier==idx[proposal].localIdentifier and assigned(photo,live[proposal]),'Current species changed')
            end
            if batch and geo then assert(locationKeys(photo,paths)==entry.locations,'Location keywords changed') end
            if old then assert(live[incorrect] and live[incorrect].localIdentifier==old.localIdentifier and assigned(photo,old),'Original assignment changed') end
        end
    end
    checkEntries(idx)
    local missing={}
    local q=proposal
    while not idx[q] do missing[#missing+1]=q; q=assert(q:match('^(.*)|[^|]+$'),'Managed root missing') end
    local summary='Assign: '..proposal..'\nRemove: '..(incorrect~='' and incorrect or '(none)')..'\nNew definitions: '..#missing
    if geo then
        local function hierarchy(path)
            return (path:gsub('^~WHERE|',''):gsub('|','  ›  '))
        end
        local defaults=location.reviewDefaults(proposal,next(mixed) and {} or prior)
        -- A short UK hierarchy can end in a locality rather than a county.
        local copy=dofile(Paths.child(_PLUGIN.path,'ReviewCopy.lua'))
        local nation,place=copy.localityDefault(proposal,chosen.reason)
        if place then
            defaults.state=nation
            defaults.city=place
            if prior.city~=place then defaults.location='' end
        end
        local Views=import 'LrView'
        local Context=import 'LrFunctionContext'
        local Binding=import 'LrBinding'
        local labels={country='Country',state='State / Province',city='City / Locality',location='Sublocation'}
        Context.callWithContext('Confirm native location',function(context)
            local props=Binding.makePropertyTable(context)
            for _,k in ipairs(location.fields) do props[k]=defaults[k] end
            local f=Views.osFactory()
            local rows={bind_to_object=props,spacing=f:control_spacing(),
                f:static_text{title=batch and ('Apply one location to '..#photos..' photos') or p:getFormattedMetadata('fileName') or '',font='<system/bold>'},
                f:static_text{title=(#missing>0 and 'Create and assign — ' or 'Use existing keyword — ')..hierarchy(proposal),width_in_chars=75,height_in_lines=2},
                f:static_text{title=incorrect~='' and (batch and 'Remove from each photo — ' or 'Remove from photo — ')..hierarchy(incorrect) or 'Keep existing location keywords',width_in_chars=75,height_in_lines=2},
                f:static_text{title='These fields won’t change the keyword path. Blanks clear fields. GPS stays unchanged.',width_in_chars=75,height_in_lines=2}}
            if approximate then
                rows[#rows+1]=f:static_text{title='An approximate GPS pin may still point to the previous location.',width_in_chars=75}
            end
            for _,k in ipairs(location.fields) do
                rows[#rows+1]=f:static_text{title=labels[k]..' (current: '..(mixed[k] and 'varies across photos' or prior[k]~='' and prior[k] or '(blank)')..')',width_in_chars=75}
                rows[#rows+1]=f:edit_field{value=Views.bind(k),immediate=true,width_in_chars=55}
            end
            if Dialogs.presentModalDialog{title='Confirm geographic metadata',contents=f:column(rows),actionVerb=batch and ('Apply to '..#photos..' photos') or 'Apply'}=='ok' then
                values={}
                for _,k in ipairs(location.fields) do values[k]=props[k] or ''; assert(#values[k]<=160 and not values[k]:find('[%c]'),'Invalid location field') end
            end
        end)
        if not values then return end
    elseif keywordMode=='choosePlant' then
        local action=#missing>0 and 'Create and assign' or 'Assign existing keyword'
        local scope=#photos==1 and 'this photo' or (#photos..' photos')
        local message=action..' — '..proposal:gsub('|',' › ')..'\n\nApply to '..scope..' and close the plant identification question.'
        if Dialogs.confirm('Assign plant keyword?',message,'Assign','Cancel')~='ok' then return end
    elseif keywordMode then
        if not keeping then
            local oldName,newName=incorrect:match('[^|]+$'),proposal:match('[^|]+$')
            local action=#missing>0 and 'Create and assign' or 'Use existing keyword'
            local message=action..' — '..proposal:gsub('|',' › ')..'\n\nRemove '..oldName..' from '..#entries..(#entries==1 and ' photo.' or ' photos.')
            if Dialogs.confirm('Replace '..oldName..' with '..newName..'?',message,'Replace','Cancel')~='ok' then return end
        end
    elseif Dialogs.confirm(label..' — confirm edited proposal?',summary,'Apply','Cancel')~='ok' then return end
    local Files=import 'LrFileUtils'
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local selected=Dialogs.runOpenPanel{title='Choose recovery destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not selected then return end
        root=selected[1]
    end
    local journal=recovery.prepare(root,photos,'Human review keyword and location correction')
    for i=#missing,1,-1 do
        local path=missing[i]
        gate(catalog,'Create approved keyword definition',function()
            recovery.verifyBefore(journal)
            local live=index(catalog)
            checkEntries(live)
            assert(not live[path],'Keyword appeared since confirmation')
            local parent,name=path:match('^(.*)|([^|]+)$')
            local k=assert(live[parent],'Missing parent')
            for _,child in ipairs(k:getChildren()) do
                assert(child:getName():lower()~=name:lower(),'Case conflict')
                for _,alias in ipairs(child:getSynonyms() or {}) do assert(alias:lower()~=name:lower(),'Synonym conflict') end
            end
            assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',k,false),'Keyword creation failed')
        end)
    end
    gate(catalog,'Apply human review correction',function()
        recovery.verifyBefore(journal)
        local live=index(catalog)
        local target=assert(live[proposal],'Proposed keyword missing')
        if idx[proposal] then assert(target.localIdentifier==idx[proposal].localIdentifier,'Selected keyword changed') end
        -- Validate the full selection before changing the first photo.
        checkEntries(live)
        for _,entry in ipairs(entries) do
            local photo,issue=entry.photo,entry.chosen
            if old then photo:removeKeyword(old) end
            if not keeping and not assigned(photo,target) then photo:addKeyword(target) end
            if geo then
                for _,k in ipairs(location.fields) do
                    if entry.prior[k]~=values[k] then photo:setRawMetadata(location.sdkKey(k),values[k]) end
                end
            end
            issue.status=keeping and 'Declined' or 'Resolved'
            issue.decisionDate=os.date('%Y-%m-%d')
            issue.resolutionEvidence=(issue.resolutionEvidence or '')..(keeping and ('\nKept '..proposal) or ('\nHuman approved: '..proposal..'; removed: '..incorrect))
            issues.write(photo,entry.records)
        end
    end)
    local live=index(catalog)
    for _,entry in ipairs(entries) do
        local photo=entry.photo
        assert(assigned(photo,assert(live[proposal])) and (not old or not assigned(photo,old)),'Assignment verification failed')
        if geo then assert(location.same(location.read(photo),values),'Location verification failed') end
        assert(issues.read(photo)==issues.pack(entry.records),'Review verification failed')
    end
    recovery.finish(journal)
    dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,photos)
    return true
end
return M

