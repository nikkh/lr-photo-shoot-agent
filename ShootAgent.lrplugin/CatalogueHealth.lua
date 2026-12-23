local M={}
local Paths=import 'LrPathUtils'
local Dialogs=import 'LrDialogs'
local function mod(name) return dofile(Paths.child(_PLUGIN.path,name..'.lua')) end
local location,policy=mod('Location'),mod('GeoQualityPolicy')
local quality,layout,recovery=mod('QualityIndex'),mod('CollectionLayout'),mod('RecoveryJournal')
local ready=mod('QualityEligibility').ready
local issues,state=mod('ReviewIssues'),mod('ClassificationState')

local function direct(photo)
    local paths={}
    for _,keyword in ipairs(photo:getRawMetadata('keywords') or {}) do
        local function pathOf(k)
            local parent=k:getParent()
            return parent and pathOf(parent)..'|'..k:getName() or k:getName()
        end
        if keyword:getAttributes().keywordType~='person' then
            local path=pathOf(keyword)
            if path:match('^~WHERE|[^|]+') then paths[path]=keyword end
        end
    end
    return paths
end

local function names(paths)
    local sorted={}
    for path in pairs(paths) do sorted[#sorted+1]=path end
    table.sort(sorted)
    return sorted
end

function M.locationPlan(paths,target)
    local keep,remove={[target]=true},{}
    for path,k in pairs(paths) do
        if path==target or path:sub(1,#target+1)==target..'|' or target:sub(1,#path+1)==path..'|' then
            keep[path]=true
        else
            remove[path]=k
        end
    end
    local _,conflict=policy.deepest(keep)
    if not conflict then return remove end
end

local function staleFindings(photo)
    local gps=photo:getPropertyForPlugin(_PLUGIN,'gpsStatus') or ''
    local flags=photo:getPropertyForPlugin(_PLUGIN,'qualityParentFlags') or ''
    local findings={}
    if gps:match('^Missing GPS') or gps=='Approximate GPS' then findings.gps=true end
    if photo:getPropertyForPlugin(_PLUGIN,'geoQuality')=='conflict' then findings.conflict=true end
    for token in flags:gmatch('%S+') do findings[token]=true end
    return findings
end

function M.recheck(catalog,selection)
    local photos,before={},{}
    for _,p in ipairs(selection) do
        if not p:getRawMetadata('isVideo') then
            photos[#photos+1]=p
            before[p]=staleFindings(p)
        end
    end
    if #photos==0 then Dialogs.message('Recheck selected photos','Select at least one still photograph.','info'); return end
    quality.refresh(catalog,photos)
    local cleared,missing,genre,conflicts,open=0,0,0,0,{}
    for _,photo in ipairs(photos) do
        local fresh=staleFindings(photo)
        for finding in pairs(before[photo]) do
            if not fresh[finding] then cleared=cleared+1; break end
        end
        if ready(photo) then
            local hasGenre=false
            for path in pairs(quality.allDirect(photo)) do
                if path:match('^~PHOTOGRAPHY|~Genre|[^|]+') then hasGenre=true; break end
            end
            if not next(direct(photo)) then missing=missing+1 end
            if not hasGenre and photo:getPropertyForPlugin(_PLUGIN,'photographicIntent')=='Photographic work' then genre=genre+1 end
            if fresh.conflict then conflicts=conflicts+1 end
        end
        for _,issue in ipairs(issues.load(photo,state.read(photo))) do
            if issue.status=='Open' then open[#open+1]=photo; break end
        end
    end
    local lines={#photos..' photos rechecked. '..cleared..' had a saved quality flag clear.'}
    if missing>0 then lines[#lines+1]=missing..' still need a location keyword.' end
    if genre>0 then lines[#lines+1]=genre..' still need a genre keyword.' end
    if conflicts>0 then lines[#lines+1]=conflicts..' still have conflicting location keywords.' end
    if #open>0 then
        lines[#lines+1]=#open..' have open review decisions.'
        if Dialogs.confirm('Recheck selected photos',table.concat(lines,'\n'),'Open review decisions','Close')=='ok' then
            dofile(Paths.child(_PLUGIN.path,'VisualReview.lua'),open)
        end
    else
        Dialogs.message('Recheck selected photos',table.concat(lines,'\n'),'info')
    end
end

function M.conflictGroup(selection)
    local photos,key,paths={}
    for _,photo in ipairs(selection) do
        if ready(photo) then
            local assigned=direct(photo)
            local _,conflict=policy.deepest(assigned)
            if conflict then
                local sorted=names(assigned)
                local signature=table.concat(sorted,'\n')
                if not key then key,paths=signature,sorted end
                if signature==key then photos[#photos+1]=photo end
            end
        end
    end
    return photos,paths
end

function M.setLocation(catalog,selection,conflictPaths)
    local photos={}
    for _,photo in ipairs(selection) do
        if ready(photo) and (conflictPaths or not next(direct(photo))) then photos[#photos+1]=photo end
    end
    if #photos==0 then
        Dialogs.message('Set location','Select picked green photos without a location keyword in Missing Location.','info')
        return
    end
    local snapshots={}
    for _,photo in ipairs(photos) do snapshots[photo]=recovery.capture(photo) end
    local target=mod('ReviewSuggestions').chooseCatalogueLocation(catalog,photos)
    if not target then return end
    local index=recovery.keywordIndex(catalog)
    local targetKeyword=index[target]
    local parent,leaf=target:match('^(.*)|([^|]+)$')
    local parentKeyword=index[parent]
    assert(targetKeyword or parentKeyword,'Location parent no longer exists.')
    local planned,removed,expected={},{},{}
    for _,photo in ipairs(photos) do
        local paths=direct(photo)
        if conflictPaths then
            assert(table.concat(names(paths),'\n')==table.concat(conflictPaths,'\n'),'Location keywords changed. Reopen Review decisions.')
        else
            assert(not next(paths),'A selected photo gained a location keyword. Reselect and try again.')
        end
        local remove=M.locationPlan(paths,target)
        if not remove then
            Dialogs.message('Choose a more specific location','That location still leaves conflicting branches. Choose the locality you want to keep.','info')
            return
        end
        planned[photo]=remove
        for path in pairs(remove) do
            local lower='|'..path:lower()..'|'
            assert(not lower:find('|~who|',1,true) and not lower:find('|~pets|',1,true)
                and not lower:find('|~relationship|',1,true) and not lower:find('|~project|',1,true),
                'Protected keyword in location branch. Check the location keywords manually.')
            removed[path]=true
        end
        local previous=location.read(photo)
        local defaults=location.reviewDefaults(target,previous)
        for _,field in ipairs(location.fields) do
            if not conflictPaths and previous[field]~='' and defaults[field]~='' and previous[field]~=defaults[field] then
                defaults=nil
                break
            end
        end
        expected[photo]=defaults or previous
    end
    local summary={'Use '..target:gsub('^~WHERE|',''):gsub('|','  ›  '),
        tostring(#photos)..' photos. GPS coordinates stay as recorded.'}
    local removeNames=names(removed)
    for _,path in ipairs(removeNames) do summary[#summary+1]='Remove '..path:gsub('^~WHERE|',''):gsub('|','  ›  ') end
    if not targetKeyword then summary[#summary+1]='Create this location keyword.' end
    summary[#summary+1]=conflictPaths and 'Update Lightroom location fields to match this choice.'
        or 'Fill blank Lightroom location fields where the selection agrees with existing fields.'
    if #photos<#selection then summary[#summary+1]=(#selection-#photos)..' other selected photos will be skipped.' end
    if Dialogs.confirm('Apply location',table.concat(summary,'\n'),'Apply location','Cancel')~='ok' then return end
    local root=import('LrPrefs').prefsForPlugin().batchRoot
    if type(root)~='string' or import('LrFileUtils').exists(root)~='directory' then
        local folder=Dialogs.runOpenPanel{title='Choose recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not folder then return end
        root=folder[1]
    end
    local journal=recovery.prepare(root,photos,'Set catalogue location')
    layout.gate(catalog,'Set catalogue location',function()
        recovery.verifyBefore(journal)
        for _,photo in ipairs(photos) do
            assert(ready(photo) and recovery.same(snapshots[photo],recovery.capture(photo)),
                'Selected photo metadata changed. Reopen the location picker.')
        end
        local live=recovery.keywordIndex(catalog)
        local keyword=live[target]
        if targetKeyword then
            assert(keyword and keyword.localIdentifier==targetKeyword.localIdentifier,'Location keyword changed.')
        else
            assert(not keyword and live[parent] and live[parent].localIdentifier==parentKeyword.localIdentifier,'Location hierarchy changed.')
            local item=live[parent]
            for _,child in ipairs(item:getChildren()) do
                assert(child:getName():lower()~=leaf:lower(),'Location already exists.')
                for _,alias in ipairs(child:getSynonyms() or {}) do
                    assert(alias:lower()~=leaf:lower(),'Location name exists as a synonym.')
                end
            end
            keyword=assert(catalog:createKeyword(leaf,{},true,item,false),'Unable to create location keyword.')
        end
        for _,photo in ipairs(photos) do
            if not direct(photo)[target] then photo:addKeyword(keyword) end
            for _,old in pairs(planned[photo]) do photo:removeKeyword(old) end
            local previous=location.read(photo)
            for _,field in ipairs(location.fields) do
                if expected[photo][field]~=previous[field] then
                    photo:setRawMetadata(location.sdkKey(field),expected[photo][field])
                end
            end
        end
    end)
    for _,photo in ipairs(photos) do
        local paths=direct(photo)
        local _,conflict=policy.deepest(paths)
        assert(paths[target] and not conflict,'Location keyword could not be verified. Inspect the catalogue before retrying.')
        assert(location.same(location.read(photo),expected[photo]),'Location fields could not be verified.')
        assert(recovery.capture(photo).gps==snapshots[photo].gps,'GPS verification failed.')
    end
    recovery.finish(journal)
    quality.refresh(catalog,photos)
    Dialogs.message('Location applied',#photos..' photos now use '..target:match('[^|]+$')..'.','info')
end

function M.reviewConflicts(catalog,selection)
    local photos,paths=M.conflictGroup(selection)
    if #photos==0 then return false end
    local readable={}
    for _,path in ipairs(paths) do readable[#readable+1]=path:gsub('^~WHERE|',''):gsub('|','  ›  ') end
    local V=import 'LrView'
    local f=V.osFactory()
    local answer=Dialogs.presentModalDialog{title='Which location is correct?',actionVerb='Choose location',
        contents=f:column{spacing=10,
            f:catalog_photo{photo=photos[1],width=410,height=240},
            f:static_text{title=#photos..' selected photos have these same conflicting location keywords.'},
            f:static_text{title=table.concat(readable,'\n'),width=520,height_in_lines=math.min(12,#readable)},
        }}
    if answer=='ok' then M.setLocation(catalog,photos,paths) end
    return true
end
return M
