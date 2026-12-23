local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local parentPolicy=dofile(Paths.child(_PLUGIN.path,'QualityPolicy.lua'))
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local M={}
local state=dofile(Paths.child(_PLUGIN.path,'ClassificationState.lua'))
local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
local colour=dofile(Paths.child(_PLUGIN.path,'Colour.lua'))
local function csv(path,header)
    local f=assert(io.open(path,'rb'))
    local s=f:read('*a'); f:close()
    s=s:gsub('^\239\187\191','')
    local rows,r,field={}, {}, {}
    local i,state=1,'start'
    local function push() r[#r+1]=table.concat(field); field={}; state='start' end
    local function finish() push(); rows[#rows+1]=r; r={} end
    while i<=#s do
        local c=s:sub(i,i)
        if state=='quoted' then
            if c=='"' then
                if s:sub(i+1,i+1)=='"' then field[#field+1]='"'; i=i+1 else state='closed' end
            else field[#field+1]=c end
        elseif c==',' then push()
        elseif c=='\r' or c=='\n' then
            finish()
            if c=='\r' and s:sub(i+1,i+1)=='\n' then i=i+1 end
        elseif state=='closed' then error('Unexpected character after CSV quote')
        elseif c=='"' then assert(state=='start','Invalid CSV quote'); state='quoted'
        else state='plain'; field[#field+1]=c end
        i=i+1
    end
    assert(state~='quoted','Unclosed CSV quote')
    if #r>0 or state~='start' then finish() end
    assert(rows[1] and table.concat(rows[1],',')==header,'Wrong CSV header: '..path)
    local result={}
    for n=2,#rows do
        assert(#rows[n]==#rows[1],'Wrong CSV field count at row '..n)
        local t={}
        for j,k in ipairs(rows[1]) do t[k]=rows[n][j] end
        result[#result+1]=t
    end
    return result
end
local function str(v) return v==nil and '' or tostring(v) end
local function sameCoordinate(a,b)
    if str(a)==str(b) then return true end
    local x,y=tonumber(a),tonumber(b)
    -- A six-decimal readback can differ by half a unit in the last place.
    -- Allow a tiny floating-point margin at the rounding boundary.
    return x~=nil and y~=nil and math.abs(x-y)<=0.000000500001
end
local function gpsText(lat,lon)
    if str(lat)=='' and str(lon)=='' then return 'no GPS' end
    return str(lat)..', '..str(lon)
end
-- Standard Lightroom label set; never alter a rejected or red record.
local function workflow(p)
    local label=str(p:getRawMetadata('colorNameForLabel')):lower()
    local pick=p:getRawMetadata('pickStatus')
    assert(pick==-1 or pick==0 or pick==1,'Cannot determine pick status')
    return label,pick,pick~=-1 and label:lower()~='red'
end
local function set(rows,key)
    local out={}
    for _,r in ipairs(rows) do assert(r[key]~='' and not out[r[key]],'Duplicate or empty '..key); out[r[key]]=r end
    return out
end
local function signature(t)
    local a={}
    for k in pairs(t) do a[#a+1]=k end
    table.sort(a); return table.concat(a,'\n')
end
local function validate(dir,catalog,resultDir,createdDefinitions,report,allowedPhotos)
    report=report or function() end
    report('Reading batch and result CSV files',0)
    resultDir=resultDir or dir
    local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'rb'),'Original completed batch required'); marker:close()
    local manifest=set(csv(Paths.child(dir,'manifest.csv'),'Key,Value'),'Key')
    assert(manifest.SchemaVersion.Value=='1','Unsupported batch schema')
    local guided=manifest.EditingGuidanceSchema~=nil
    if guided then
        assert(manifest.EditingGuidanceSchema.Value=='1' and manifest.AssessmentRubric,'Unsupported editing guidance schema')
    end
    local version=manifest.PluginVersion and manifest.PluginVersion.Value
    local legacyLabels=guided and (version=='2.0.0.13' or version=='2.0.0.14')
    local preview=version and tonumber(version:match('^2%.0%.0%.(%d+)$'))
    -- The stable 2.0.0 export uses build zero and the current label reader.
    local legacyLabelReader=guided and preview and preview>0 and preview<26 and (preview<25 and 'raw' or 'formatted')
    local studio=guided and dofile(Paths.child(_PLUGIN.path,'StudioModel.lua'))
    local batch=manifest.BatchID.Value
    local enrichment=manifest.EnrichmentVersion and manifest.EnrichmentVersion.Value or ''
    assert(enrichment=='' or enrichment=='enrichment-1','Unsupported enrichment version')
    local original=set(csv(Paths.child(dir,'metadata.csv'),'PhotoID,PhotoUUID,Filename,VirtualCopy,CaptureDate,Camera,Lens,FocalLength,Aperture,ShutterSpeed,ISO,FileType,Rating,Title,Caption,Latitude,Longitude,PreviewPath,Status'..(guided and ',GuidanceStage' or '')),'PhotoID')
    local snapshots
    local snapshotPath=Paths.child(dir,'classification-state.csv')
    if Files.exists(snapshotPath)=='file' then
        snapshots=set(csv(snapshotPath,'PhotoID,'..table.concat(state.fields,',')),'PhotoID')
    end
    local exported=set(csv(Paths.child(dir,'keywords.csv'),'KeywordPath,IncludeOnExport'),'KeywordPath')
    local assignments={}
    for _,r in ipairs(csv(Paths.child(dir,'assignments.csv'),'PhotoID,KeywordPath')) do
        assert(original[r.PhotoID] and exported[r.KeywordPath],'Invalid original assignment')
        assignments[r.PhotoID]=assignments[r.PhotoID] or {}
        assignments[r.PhotoID][r.KeywordPath]=true
    end
    local results=set(csv(Paths.child(resultDir,'results.csv'),'SchemaVersion,BatchID,PhotoID,PhotoUUID,Title,Caption,Rating,ReviewCategories,ReviewReasons,ProposedKeywords'),'PhotoID')
    local colourSnapshots,colourResults
    local colourFile=Paths.child(resultDir,'result-colours.csv')
    if manifest.ColourSchema then
        assert(manifest.ColourSchema.Value=='1' and Files.exists(colourFile)=='file','Colour results required')
        colourSnapshots=set(csv(Paths.child(dir,'colour-state.csv'),'PhotoID,'..table.concat(colour.fields,',')),'PhotoID')
        colourResults=set(csv(colourFile,colour.header),'PhotoID')
        for id,r in pairs(colourResults) do
            local o=assert(original[id],'Unknown colour photo')
            assert(results[id] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Colour identity mismatch: '..id)
            colour.parse(r)
        end
        for id in pairs(results) do assert(colourResults[id],'Missing colour result: '..id) end
    else assert(not Files.exists(colourFile),'Fresh colour export required') end
    local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
    local intentSnapshots,intentResults
    local intentFile=Paths.child(resultDir,'result-intent.csv')
    if manifest.IntentSchema then
        assert(manifest.IntentSchema.Value=='1' and Files.exists(intentFile)=='file','Photographic Intent results required')
        intentSnapshots=set(csv(Paths.child(dir,'intent-state.csv'),'PhotoID,'..table.concat(intent.fields,',')),'PhotoID')
        intentResults=set(csv(intentFile,intent.header),'PhotoID')
        for id,r in pairs(intentResults) do
            local o=assert(original[id],'Unknown intent photo')
            assert(results[id] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Intent identity mismatch')
        end
    else assert(not Files.exists(intentFile),'Fresh intent export required') end
    local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
    local locationSnapshots,locationResults
    local locationFile=Paths.child(resultDir,'result-locations.csv')
    if manifest.LocationSchema then
        assert(manifest.LocationSchema.Value=='1' and Files.exists(locationFile)=='file','Location results required')
        locationSnapshots=set(csv(Paths.child(dir,'location-state.csv'),'PhotoID,'..table.concat(location.fields,',')),'PhotoID')
        locationResults=set(csv(locationFile,location.header),'PhotoID')
        for id,r in pairs(locationResults) do
            local o=assert(original[id],'Unknown location photo')
            assert(results[id] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Location identity mismatch')
        end
    else assert(not Files.exists(locationFile),'Fresh location export required') end
    local assessmentSnapshots
    if manifest.AssessmentRubric then
        assert(assessment.supports(manifest.AssessmentRubric.Value),'Unsupported export assessment rubric')
        assessmentSnapshots=set(csv(Paths.child(dir,'assessment-state.csv'),'PhotoID,'..table.concat(guided and assessment.guidedFields or assessment.fields,',')),'PhotoID')
    end
    local assessments={}
    local assessmentFile=Paths.child(resultDir,'result-assessments.csv')
    if manifest.AssessmentRubric then assert(Files.exists(assessmentFile)=='file','AI assessment results required for this export') end
    if Files.exists(assessmentFile)=='file' then
        for _,r in ipairs(csv(assessmentFile,guided and assessment.guidedHeader or assessment.header)) do
            local o=assert(original[r.PhotoID],'Assessment photo not in original batch')
            assert(results[r.PhotoID] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Assessment identity mismatch')
            assert(not assessments[r.PhotoID],'Duplicate assessment')
            local expected=manifest.AssessmentRubric and manifest.AssessmentRubric.Value or 'pilot-1'
            assert(r.RubricVersion==expected or (expected=='pilot-1' and r.RubricVersion=='pilot-2'),'Assessment rubric mismatch')
            local stage=o.GuidanceStage
            -- Old exports collapsed some unlabelled frames into Other label.
            -- Validate optional advice here and decide whether to use it against the live photo.
            if legacyLabels and stage=='Other label' and r.EditingGuidance~='' then stage='Editing advice' end
            assessments[r.PhotoID]=assessment.parse(r,stage)
        end
        for id in pairs(results) do assert(assessments[id],'Missing AI assessment: '..id) end
    end
    local incomingIssues,issueKeys={},{}
    local issueFile=Paths.child(resultDir,'result-review-issues.csv')
    local structured=Files.exists(issueFile)=='file'
    if manifest.ReviewIssueSchema then
        assert(manifest.ReviewIssueSchema.Value=='1' and structured,'Structured review issue CSV required')
    end
    if structured then
        for _,r in ipairs(csv(issueFile,issues.header)) do
            local o=assert(original[r.PhotoID],'Unknown review photo')
            if r.ProposedKeyword~='' then assert(dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua')).assignable(r.ProposedKeyword),'Retired or manually managed proposal') end
            assert(results[r.PhotoID] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Review issue identity mismatch')
            assert(#r.IssueKey<=240 and r.IssueKey:match('^[%w][%w_.:%-]+$') and not r.IssueKey:match('^legacy%-'),'Invalid review issue key')
            assert(r.Category:match('%S') and #r.Category<=128 and not r.Category:find('[\r\n%z]'),'Invalid review category')
            assert(r.Reason:match('%S') and #r.Reason<=4096 and not r.Reason:find('%z'),'Invalid review reason')
            assert(#r.ProposedKeyword<=512 and #r.IncorrectKeyword<=512 and not r.ProposedKeyword:find('[\r\n%z]') and not r.IncorrectKeyword:find('[\r\n%z]'),'Invalid review keyword')
            assert(r.IncorrectKeyword=='' or (r.ProposedKeyword~='' and r.ProposedKeyword~=r.IncorrectKeyword),'Replacement proposal requires distinct keyword')
            issueKeys[r.PhotoID]=issueKeys[r.PhotoID] or {}
            assert(not issueKeys[r.PhotoID][r.IssueKey],'Duplicate review issue key')
            issueKeys[r.PhotoID][r.IssueKey]=true
            incomingIssues[r.PhotoID]=incomingIssues[r.PhotoID] or {}
            local i=issues.legacy(r.IssueKey,r.Category,r.Reason,r.ProposedKeyword,batch)
            i.incorrect=r.IncorrectKeyword
            incomingIssues[r.PhotoID][#incomingIssues[r.PhotoID]+1]=i
        end
    end
    local resolutions,resolutionKeys={},{}
    local resolutionFile=Paths.child(resultDir,'result-review-resolutions.csv')
    if manifest.ReviewResolutionSchema then
        assert(manifest.ReviewResolutionSchema.Value=='1' and Files.exists(resolutionFile)=='file','Review resolution CSV required')
    end
    if Files.exists(resolutionFile)=='file' then
        assert(manifest.ReviewResolutionSchema,'Fresh reconciliation export required')
        for _,c in ipairs(csv(resolutionFile,issues.resolutionHeader)) do
            local o=assert(original[c.PhotoID],'Unknown resolution photo')
            assert(results[c.PhotoID] and o.Status=='EXPORTED' and c.PhotoUUID==o.PhotoUUID and c.BatchID==batch,'Resolution identity mismatch')
            assert(c.Evidence:match('%S') and #c.Evidence<=4096 and not c.Evidence:find('%z'),'Resolution evidence required')
            local k=c.ConfirmedKeyword
            assert(#k<=512 and exported[k] and not k:match('|~[^|]+$') and
                (k:match('^~WHAT|') or k:match('^~ATTRIBUTE|') or
                (c.ResolutionType=='Genre corrected' and k:match('^~PHOTOGRAPHY|~Genre|'))),'Invalid confirmation keyword')
            resolutionKeys[c.PhotoID]=resolutionKeys[c.PhotoID] or {}
            assert(not resolutionKeys[c.PhotoID][c.IssueKey],'Duplicate resolution')
            resolutionKeys[c.PhotoID][c.IssueKey]=true
            resolutions[c.PhotoID]=resolutions[c.PhotoID] or {}
            resolutions[c.PhotoID][#resolutions[c.PhotoID]+1]=c
        end
    end
    local reviewSnapshots
    if manifest.ReviewIssueSchema then
        reviewSnapshots=set(csv(Paths.child(dir,'review-state.csv'),'PhotoID,Ledger'),'PhotoID')
    end
    local additions={}
    for _,r in ipairs(csv(Paths.child(resultDir,'result-keywords.csv'),'PhotoID,KeywordPath')) do
        assert(results[r.PhotoID],'Unknown result assignment photo')
        additions[r.PhotoID]=additions[r.PhotoID] or {}
        assert(not additions[r.PhotoID][r.KeywordPath],'Duplicate result keyword')
        additions[r.PhotoID][r.KeywordPath]=true
    end
    local removals={}
    local removalFile=Paths.child(resultDir,'result-removals.csv')
    if Files.exists(removalFile)=='file' then
        for _,r in ipairs(csv(removalFile,'PhotoID,KeywordPath,ReplacementPath,Reason')) do
            assert(results[r.PhotoID],'Unknown correction photo')
            assert(r.Reason:match('%S') and #r.Reason<=1024,'Correction requires concise reason')
            assert(r.KeywordPath~=r.ReplacementPath,'Correction must change keyword')
            removals[r.PhotoID]=removals[r.PhotoID] or {}
            assert(not removals[r.PhotoID][r.KeywordPath],'Duplicate removal')
            removals[r.PhotoID][r.KeywordPath]=r
        end
    end
    local textCorrections={}
    local textFile=Paths.child(resultDir,'result-text-corrections.csv')
    if Files.exists(textFile)=='file' then
        for _,c in ipairs(csv(textFile,'PhotoID,PhotoUUID,BatchID,Field,OriginalText,ReplacementText,CorrectionType,Reason')) do
            local o=assert(original[c.PhotoID],'Unknown text correction photo')
            local r=assert(results[c.PhotoID],'Missing result for text correction')
            assert(o.Status=='EXPORTED' and c.PhotoUUID==o.PhotoUUID and c.BatchID==batch,'Text correction identity mismatch')
            assert(c.Field=='Title' or c.Field=='Caption','Unsupported text correction field')
            assert(c.OriginalText:match('%S') and c.OriginalText==o[c.Field],'Text correction original does not match export')
            assert(c.ReplacementText:match('%S') and c.ReplacementText~=c.OriginalText,'Empty or unchanged replacement')
            assert(#c.ReplacementText<=(c.Field=='Title' and 512 or 4096) and not c.ReplacementText:find('%z'),'Invalid replacement text')
            assert(c.Reason:match('%S') and #c.Reason<=1024,'Text correction requires reason')
            assert(c.CorrectionType=='Factual error' or c.CorrectionType=='Placeholder','Unsupported text correction type')
            if c.CorrectionType=='Placeholder' then
                local normalized=c.OriginalText:match('^%s*(.-)%s*$'):lower()
                assert(normalized=='default' or normalized=='olympus digital camera' or normalized==c.Field:lower(),'Unrecognised placeholder; preserve or request review')
            end
            assert(r[c.Field]=='','Cannot populate and correct same field')
            textCorrections[c.PhotoID]=textCorrections[c.PhotoID] or {}
            assert(not textCorrections[c.PhotoID][c.Field],'Duplicate text correction')
            textCorrections[c.PhotoID][c.Field]=c
        end
    end
    report('Checking keyword hierarchy',0.25)
    local exact,byId={},{} 
    local allowed={['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true,['~REVIEW']=true}
    local function walk(k,parent,root)
        local name=k:getName()
        if name=='~WHO' or name=='~Pets' or name=='~Relationship' or k:getAttributes().keywordType=='person' or (root=='~WHAT' and name=='~Occasion') then return end
        if not parent and not allowed[name] then return end
        local path=parent and parent..'|'..name or name
        assert(not exact[path],'Duplicate live path')
        exact[path]=k; byId[k.localIdentifier]=path
        for _,child in ipairs(k:getChildren()) do walk(child,path,root or name) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k,nil,nil) end
    -- Only definitions created by this import may extend its export vocabulary.
    for path,id in pairs(createdDefinitions or {}) do
        assert(exact[path] and tostring(exact[path].localIdentifier)==id,'New definition changed: '..path)
        exported[path]={KeywordPath=path,IncludeOnExport=tostring(exact[path]:getAttributes().includeOnExport)}
    end
    local spec=dofile(Paths.child(_PLUGIN.path,'KeywordSpec.lua'))
    local genrePolicy=dofile(Paths.child(_PLUGIN.path,'GenrePolicy.lua'))
    local policy=dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua'))
    local approved={}
    for _,path in ipairs(spec.paths) do
        if not path:match('|~[^|]+$') and path:find('|',1,true) then approved[path]=true end
    end
    for path in pairs(exported) do
        if exact[path] and genrePolicy.allowed(path) then approved[path]=true end
    end
    local auto=dofile(Paths.child(_PLUGIN.path,'AutoAttributes.lua'))
    local dynamic=dofile(Paths.child(_PLUGIN.path,'DynamicKeywords.lua'))
    local automatic,autoSeen={},{}
    local dynamicFile=Paths.child(resultDir,'result-dynamic-keywords.csv')
    if Files.exists(dynamicFile)=='file' then
        assert(manifest.DynamicKeywordSchema and manifest.DynamicKeywordSchema.Value=='1','Fresh dynamic keyword export required')
        for _,r in ipairs(csv(dynamicFile,dynamic.header)) do
            local o=assert(original[r.PhotoID],'Unknown dynamic keyword photo')
            assert(results[r.PhotoID] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Dynamic keyword identity mismatch')
            assert(dynamic.parts(r.KeywordPath) and policy.assignable(r.KeywordPath),'Protected or invalid dynamic keyword path')
            assert(r.Confidence=='High' or r.Confidence=='Uncertain','Invalid confidence')
            assert(r.Evidence:match('%S') and #r.Evidence<=1024 and not r.Evidence:find('%z'),'Evidence required')
            autoSeen[r.PhotoID]=autoSeen[r.PhotoID] or {}
            assert(not autoSeen[r.PhotoID][r.KeywordPath],'Duplicate dynamic keyword')
            autoSeen[r.PhotoID][r.KeywordPath]=true
            r.dynamic=true
            automatic[r.PhotoID]=automatic[r.PhotoID] or {}
            automatic[r.PhotoID][#automatic[r.PhotoID]+1]=r
        end
    end
    local autoFile=Paths.child(resultDir,'result-auto-attributes.csv')
    if Files.exists(autoFile)=='file' then
        assert(manifest.AutoAttributeSchema and manifest.AutoAttributeSchema.Value=='1','Fresh auto-attribute export required')
        for _,r in ipairs(csv(autoFile,auto.header)) do
            local o=assert(original[r.PhotoID],'Unknown automatic attribute photo')
            assert(results[r.PhotoID] and o.Status=='EXPORTED' and r.PhotoUUID==o.PhotoUUID and r.BatchID==batch,'Automatic attribute identity mismatch')
            assert(#r.KeywordPath<=512 and r.KeywordPath:match('^~ATTRIBUTE|~[^|]+|[^|]+$') and policy.assignable(r.KeywordPath),'Invalid automatic attribute path')
            assert(r.Confidence=='High' or r.Confidence=='Uncertain','Invalid confidence')
            assert(r.Evidence:match('%S') and #r.Evidence<=1024 and not r.Evidence:find('%z'),'Evidence required')
            autoSeen[r.PhotoID]=autoSeen[r.PhotoID] or {}
            assert(not autoSeen[r.PhotoID][r.KeywordPath],'Duplicate automatic attribute')
            autoSeen[r.PhotoID][r.KeywordPath]=true
            automatic[r.PhotoID]=automatic[r.PhotoID] or {}
            automatic[r.PhotoID][#automatic[r.PhotoID]+1]=r
        end
    end
    report('Indexing catalogue photographs',0.45)
    local photos={}
    for _,p in ipairs(catalog:getAllPhotos()) do photos[tostring(p.localIdentifier)]=p end
    local plan={}
    for id,o in pairs(original) do
        if o.Status=='EXPORTED' then assert(results[id],'Missing result for '..id) end
    end
    local total,checked=0,0
    for _ in pairs(results) do total=total+1 end
    for id,r in pairs(results) do
        checked=checked+1
        report('Validating photograph '..checked..' of '..total,0.5+0.5*(checked-1)/math.max(1,total))
        assert(not allowedPhotos or allowedPhotos[id],
            'This batch includes photos outside the dashboard selection. Select the full batch in Grid and reopen the dashboard, or use Process photographs to import that batch.')
        local o=assert(original[id],'Photo not in batch: '..id)
        assert(o.Status=='EXPORTED' and r.BatchID==batch and r.PhotoUUID==o.PhotoUUID,'Result identity mismatch: '..id)
        -- Schema 2 is an explicit assertion that the complete classification
        -- workflow was performed, even when no metadata changes are necessary.
        -- Do not accept ambiguous assessment-era schema 1 results as complete.
        if manifest.AssessmentRubric or next(assessments) then
            assert(r.SchemaVersion=='2','Comprehensive classification results required (schema 2); calibration-only or older results must be regenerated: '..id)
        else
            assert(r.SchemaVersion=='1' or r.SchemaVersion=='2','Unsupported result schema: '..id)
        end
        local p=assert(photos[id],'Photo missing: '..id)
        assert(p:getRawMetadata('uuid')==o.PhotoUUID,'Live UUID mismatch: '..id)
        local changed={}
        if str(p:getFormattedMetadata('title'))~=o.Title then changed[#changed+1]='title' end
        if str(p:getFormattedMetadata('caption'))~=o.Caption then changed[#changed+1]='caption' end
        local rating,exportedRating=str(p:getRawMetadata('rating')),o.Rating
        if rating=='' then rating='0' end
        if exportedRating=='' then exportedRating='0' end
        if rating~=exportedRating then changed[#changed+1]='Lightroom star rating' end
        if #changed>0 then
            error('Changed since export for '..(o.Filename~='' and o.Filename or id)..': '..table.concat(changed,', ')..
                '. Export a fresh batch to keep the current Lightroom metadata.',0)
        end
        local gps=p:getRawMetadata('gps')
        local lat,lon
        if type(gps)=='table' then lat,lon=gps.latitude,gps.longitude end
        if not (sameCoordinate(lat,o.Latitude) and sameCoordinate(lon,o.Longitude)) then
            error('GPS changed for '..(o.Filename~='' and o.Filename or id)..
                '\nAt export: '..gpsText(o.Latitude,o.Longitude)..
                '\nIn Lightroom: '..gpsText(lat,lon)..
                '\nCheck the map before retrying. If the new position is correct, export a fresh batch.',0)
        end
        local current={}
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            local path=byId[k.localIdentifier]
            if path then current[path]=true end
        end
        assert(signature(current)==signature(assignments[id] or {}),'Keyword assignments changed: '..id)
        local saved=state.read(p)
        local previously=next(state.history(saved))~=nil or saved.reviewStatus~=''
        assert(not state.history(saved)[batch],'Batch already applied: '..id)
        if snapshots then
            assert(snapshots[id] and state.same(saved,snapshots[id]),'Classification or review state changed since export: '..id)
        else
            assert(not previously,'Reclassification requires a fresh export using the current plugin: '..id)
        end
        assert(r.Title=='' or o.Title=='','Cannot replace title: '..id)
        assert(r.Caption=='' or o.Caption=='','Cannot replace caption: '..id)
        assert(r.Rating=='','Native rating proposals no longer supported; return blank Rating: '..id)
        if guided then
            local live=studio.stage(p)
            local recovered=legacyLabels and o.GuidanceStage=='Other label' and live=='Editing advice'
            local changedReader=legacyLabelReader and live~=o.GuidanceStage
                and (live=='Other label' or live=='Editing advice')
                and studio.stage(p,legacyLabelReader)==o.GuidanceStage
            assert(live==o.GuidanceStage or recovered or changedReader,'Editing stage changed since export. Export again for photo '..id)
            if live=='Other label' or live=='Rejected' or ((recovered or changedReader) and assessments[id].editingGuidance=='') then
                assessments[id].editingGuidance=nil
            end
        end
        local oldAssessment=assessment.read(p,guided)
        if assessmentSnapshots then
            assert(assessmentSnapshots[id] and assessment.same(oldAssessment,assessmentSnapshots[id]),'AI assessment changed since export: '..id)
        end
        assert((r.ReviewCategories=='')==(r.ReviewReasons==''),'Review categories/reasons mismatch')
        assert(r.ProposedKeywords=='' or r.ReviewReasons~='','Proposed keywords require review')
        local oldColour,newColour
        if colourSnapshots then
            oldColour=colour.read(p)
            assert(colourSnapshots[id] and colour.same(oldColour,colourSnapshots[id]),'Colour metadata changed since export: '..id)
            newColour=colour.parse(colourResults[id])
        end
        local oldIntent,newIntent
        if intentSnapshots then
            oldIntent=intent.read(p)
            assert(intentSnapshots[id] and intent.same(oldIntent,intentSnapshots[id]),'Intent changed since export: '..id)
            newIntent=intent.propose(oldIntent,assert(intentResults[id],'Missing intent result: '..id))
        end
        local oldLedger=issues.read(p)
        if reviewSnapshots then
            assert(reviewSnapshots[id] and reviewSnapshots[id].Ledger==oldLedger,'Structured review changed since export: '..id)
        else
            assert(oldLedger=='','Structured review requires a fresh export: '..id)
        end
        local incoming=incomingIssues[id] or {}
        if structured then
            assert(r.ReviewCategories=='' and r.ReviewReasons=='' and r.ProposedKeywords=='','Use structured issue CSV rather than legacy review columns')
        elseif r.ReviewReasons~='' then
            incoming={issues.legacy('legacy-incoming:'..batch,r.ReviewCategories,r.ReviewReasons,r.ProposedKeywords,batch)}
        end
        local oldRecords=issues.load(p,saved)
        local oldLocation,newLocation,locationPath
        local autoPaths={}
        if locationSnapshots then
            oldLocation=location.read(p)
            assert(locationSnapshots[id] and location.same(oldLocation,locationSnapshots[id]),'Location changed since export: '..id)
            local lr=assert(locationResults[id],'Missing location result: '..id)
            newLocation,locationPath=location.propose(oldLocation,lr,o,manifest,exact,exported,current)
            if locationPath and not current[locationPath] then
                autoPaths[locationPath]={decision=exact[locationPath] and 'existing' or 'create',evidence=lr.Evidence,parent=exact[locationPath:match('^(.*)|[^|]+$')],dynamic=true}
            end
        end
        for _,a in ipairs(automatic[id] or {}) do
            local target,decision
            if a.dynamic then target,decision=dynamic.decide(a.KeywordPath,a.Confidence,exact,exported,policy)
            else target,decision=auto.decide(a.KeywordPath,a.Confidence,exact,exported) end
            local blocked=false
            for _,old in ipairs(oldRecords) do
                if old.proposed==a.KeywordPath and (old.status=='Declined' or old.status=='Open') then blocked=true end
            end
            for _,issue in ipairs(incoming) do if issue.proposed==a.KeywordPath then blocked=true end end
            if not blocked then
                if target then
                    if not current[target] and not (additions[id] or {})[target] then
                        autoPaths[target]={decision=decision,evidence=a.Evidence,parent=exact[target:match('^(.*)|[^|]+$')],dynamic=a.dynamic}
                    end
                else
                    local key='auto-attribute:'..a.KeywordPath:gsub('[^%w_.:%-]','_')
                    local duplicate=false
                    for _,old in ipairs(incoming) do if old.key==key then duplicate=true end end
                    if not duplicate then incoming[#incoming+1]=issues.legacy(key,'New keyword',decision..': '..a.Evidence,a.KeywordPath,batch) end
                end
            end
        end
        local reviewRecords,addedIssues,suppressedIssues=issues.merge(oldRecords,incoming,batch)
        local existingIssueKeys={}
        for _,issue in ipairs(issues.load(p,saved)) do existingIssueKeys[issue.key]=true end
        local keys={}
        for path in pairs(additions[id] or {}) do
            assert(policy.assignable(path),'Retired or manually managed keyword: '..path)
            local root=path:match('^([^|]+)|')
            assert(root=='~WHAT' or root=='~ATTRIBUTE' or root=='~PHOTOGRAPHY' or root=='~CONTEXT' or root=='~WHERE','Protected keyword path')
            assert(not path:match('|~[^|]+$'),'Organisational keyword not assignable')
            if root=='~PHOTOGRAPHY' or root=='~CONTEXT' then assert(approved[path],'Legacy or unapproved photographic keyword') end
            if root=='~WHERE' then error('Geographic assignment deferred until verified geocoder is implemented') end
            assert(exported[path] and exact[path],'Unknown keyword: '..path)
            assert(not current[path],'Already assigned: '..path)
            -- Build the assignment list after validation and parent filtering.
        end
        local corrections={}
        for path,change in pairs(removals[id] or {}) do
            local root=path:match('^([^|]+)|')
            local replacementRoot=change.ReplacementPath:match('^([^|]+)|')
            assert(root=='~WHAT' or root=='~ATTRIBUTE' or root=='~PHOTOGRAPHY','Protected removal path')
            assert(policy.assignable(change.ReplacementPath),'Retired or manually managed replacement')
            assert(root==replacementRoot,'Replacement must be in same classification dimension')
            assert(not path:match('|~[^|]+$') and not change.ReplacementPath:match('|~[^|]+$'),'Organisational keyword correction prohibited')
            if root=='~PHOTOGRAPHY' then
                assert(path:match('^~PHOTOGRAPHY|~Genre|') or path:match('^~PHOTOGRAPHY|~Environment|'),'Only genre/environment corrections supported')
                local legacyCrossDimension={
                    ['~PHOTOGRAPHY|~Genre|macro photography']='~PHOTOGRAPHY|~Technique|Macro',
                    ['~PHOTOGRAPHY|~Genre|urban photography']='~PHOTOGRAPHY|~Environment|Urban',
                    ['~PHOTOGRAPHY|~Genre|rural photography']='~PHOTOGRAPHY|~Environment|Rural',
                }
                assert(change.ReplacementPath:match('^~PHOTOGRAPHY|~Genre|') and path:match('^~PHOTOGRAPHY|~Genre|') or change.ReplacementPath:match('^~PHOTOGRAPHY|~Environment|') and path:match('^~PHOTOGRAPHY|~Environment|') or legacyCrossDimension[path]==change.ReplacementPath,'Replacement must be in same photographic category or an explicitly supported legacy migration')
                assert(approved[change.ReplacementPath],'Unapproved replacement')
            end
            assert(current[path] and exported[path] and exact[path],'Removal must be an existing direct assignment: '..path)
            assert(not (additions[id] or {})[path],'Cannot add and remove same keyword')
            assert(exported[change.ReplacementPath] and exact[change.ReplacementPath],'Unknown replacement')
            assert(current[change.ReplacementPath] or (additions[id] or {})[change.ReplacementPath],'Replacement must be retained or added')
            assert(not (removals[id] or {})[change.ReplacementPath],'Replacement also removed')
            corrections[#corrections+1]={old=exact[path],new=exact[change.ReplacementPath],path=path,replacement=change.ReplacementPath,reason=change.Reason}
        end
        table.sort(corrections,function(a,b) return a.path<b.path end)
        for path in pairs(autoPaths) do assert(not (removals[id] or {})[path],'Cannot remove automatic attribute') end
        local finalKeywords={}
        for path in pairs(current) do finalKeywords[path]=true end
        for path in pairs(additions[id] or {}) do finalKeywords[path]=true end
        for path in pairs(autoPaths) do finalKeywords[path]=true end
        for path in pairs(removals[id] or {}) do finalKeywords[path]=nil end
        local skipped=parentPolicy.suppress(finalKeywords,current,autoPaths,corrections)
        for path in pairs(additions[id] or {}) do
            if not skipped[path] then keys[#keys+1]=exact[path] end
        end
        for _,c in ipairs(resolutions[id] or {}) do assert(existingIssueKeys[c.IssueKey],'Cannot resolve newly raised issue') end
        local genreCorrections={}
        for _,c in ipairs(corrections) do
            if c.path:match('^~PHOTOGRAPHY|~Genre|') and c.replacement:match('^~PHOTOGRAPHY|~Genre|') then
                genreCorrections[c.path]=c.replacement
            end
        end
        -- A redundant legacy wildlife assignment may be removed by the same
        -- explicit replacement mechanism as any other directly assigned genre.
        -- Neither arbitrary legacy dimensions nor unapproved targets are permitted.
        if manifest.ViewpointSchema then
            for _,dimension in ipairs({'Viewpoint','Inclination'}) do
                local prefix='~PHOTOGRAPHY|~'..dimension..'|'
                local count=0
                for path in pairs(finalKeywords) do if path:sub(1,#prefix)==prefix then count=count+1 end end
                assert(count<=1,'Conflicting '..dimension..' assignments: '..id)
            end
        end
        local autoResolved=issues.reconcile(reviewRecords,resolutions[id] or {},issueKeys[id] or {},finalKeywords,batch,os.date('%Y-%m-%d'),genreCorrections)
        local finalText={}
        for _,field in ipairs({'Title','Caption'}) do
            local correction=(textCorrections[id] or {})[field]
            finalText[field:lower()]=correction and correction.ReplacementText or (r[field]~='' and r[field] or o[field])
        end
        autoResolved=autoResolved+issues.closePlaceholders(reviewRecords,finalText,os.date('%Y-%m-%d'),batch)
        autoResolved=autoResolved+issues.closeObsoleteGenres(reviewRecords,finalKeywords,os.date('%Y-%m-%d'),batch)
        local reviewSummary=issues.summary(reviewRecords)
        for _,field in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
            assert(#reviewSummary[field]<512,'Searchable review field exceeds 511 bytes: '..id..' / '..field)
        end
        local oldLabel,pick,eligible=workflow(p)
        -- Only a developed yellow photo may advance to green.
        eligible=eligible and (oldLabel=='yellow' or oldLabel=='green')
        plan[#plan+1]={photo=p,result=r,oldLocation=oldLocation,newLocation=newLocation,locationPath=locationPath,oldIntent=oldIntent,newIntent=newIntent,oldColour=oldColour,newColour=newColour,skipped=skipped,keys=keys,autoPaths=autoPaths,oldLabel=oldLabel,pick=pick,eligible=eligible,saved=saved,previously=previously,corrections=corrections,assessment=assessments[id],oldAssessment=oldAssessment,textCorrections=textCorrections[id] or {},originalTitle=o.Title,originalCaption=o.Caption,oldLedger=oldLedger,reviewRecords=reviewRecords,reviewSummary=reviewSummary,addedIssues=addedIssues,suppressedIssues=suppressedIssues,autoResolved=autoResolved,resolutions=resolutions[id] or {}}
    end
    assert(#plan>0,'No results')
    table.sort(plan,function(a,b) return a.result.PhotoID<b.result.PhotoID end)
    return plan,batch,enrichment
end
function M.run(apply,capturedSelection)
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            Context.callWithContext('Import classification results',function(context)
            local start=prefs.lastBatchFolder
            if type(start)~='string' or Files.exists(start)~='directory' then start=prefs.batchRoot end
            if type(start)~='string' or Files.exists(start)~='directory' then start=nil end
            local selected=Dialogs.runOpenPanel{title='Select batch folder or returned results ZIP',canChooseFiles=true,canChooseDirectories=true,allowsMultipleSelection=false,initialDirectory=start}
            if not selected then return end
            local dir,archive=selected[1],nil
            if Files.exists(dir)=='file' then
                assert(Paths.extension(dir):lower()=='zip','Select a results ZIP or original batch folder')
                archive=dir; dir=Paths.parent(dir)
            else
                assert(Files.exists(dir)=='directory','Select a batch folder or ZIP')
                local matches={}
                for file in Files.files(dir) do
                    local leaf=Paths.leafName(file):lower()
                    if leaf:match('%-results%.zip$') or leaf:match('%-results %(%d+%)%.zip$') then matches[#matches+1]=file end
                end
                assert(#matches<=1,'Multiple results ZIPs found; select the intended ZIP explicitly')
                archive=matches[1]
            end
            assert(Files.exists(Paths.child(dir,'COMPLETE.txt'))=='file','Place the returned ZIP inside its original completed batch folder')
            local progress=Progress{title=label..' — validating results',functionContext=context}
            progress:setCancelable(true)
            local function preflight(caption,fraction)
                progress:setCaption(caption)
                progress:setPortionComplete(fraction,1)
                Tasks.yield()
                if progress:isCanceled() then error('Import cancelled before catalogue changes') end
            end
            preflight('Opening results archive',0)
            local resultDir=archive and dofile(Paths.child(_PLUGIN.path,'ResultsArchive.lua')).stage(dir,archive,context) or dir
            local catalog=App.activeCatalog()
            local allowedPhotos
            if capturedSelection then
                allowedPhotos={}
                for _,photo in ipairs(capturedSelection) do allowedPhotos[tostring(photo.localIdentifier)]=true end
            end
            local plan,batch,enrichment=validate(dir,catalog,resultDir,nil,function(c,f) preflight(c,0.05+0.90*f) end,allowedPhotos)
            preflight('Validation complete',1)
            progress:done()
            prefs.lastBatchFolder=dir
            local guidanceCount=0
            local count,review,green,protected,reclassified,deferred,removed,assessed=0,0,0,0,0,0,0,0
            local textCount,newIssues,autoResolved=0,0,0
            for _,e in ipairs(plan) do
                for _ in pairs(e.textCorrections) do textCount=textCount+1 end
                removed=removed+#e.corrections
                if e.assessment then
                    assessed=assessed+1
                    if (e.assessment.editingGuidance or '')~='' then guidanceCount=guidanceCount+1 end
                end
                if e.previously then
                    reclassified=reclassified+1
                    -- Previously decided issues are retained individually.
                end
                newIssues=newIssues+e.addedIssues
                autoResolved=autoResolved+e.autoResolved
                deferred=deferred+e.suppressedIssues
                if not e.eligible then protected=protected+1
                elseif e.oldLabel~='green' then green=green+1 end
            end
            for _,e in ipairs(plan) do count=count+#e.keys; if e.reviewSummary.open>0 then review=review+1 end end
            local summary=#plan..' photographs (comprehensive classification); '..count..' keyword additions; '..review..' requiring review.\n'..green..' to label Green; '..protected..' labels protected.'
            summary=summary..'\n'..reclassified..' previously classified. '..newIssues..' new review issues; '..deferred..' previously decided issues not reopened.'
            summary=summary..'\n'..autoResolved..' obsolete issues automatically resolved with evidence.'
            local suppressedParents=0
            for _,e in ipairs(plan) do for _ in pairs(e.skipped) do suppressedParents=suppressedParents+1 end end
            summary=summary..'\n'..suppressedParents..' redundant incoming subject parents skipped.'
            summary=summary..'\n'..removed..' explicit keyword corrections.'
            summary=summary..'\n'..assessed..' independent AI assessments; native stars unchanged.'
            summary=summary..'\n'..textCount..' explicit title/caption corrections.'
            local autoTotal=0
            for _,e in ipairs(plan) do for _ in pairs(e.autoPaths) do autoTotal=autoTotal+1 end end
            summary=summary..'\n'..autoTotal..' automatic keyword assignments (may create controlled keywords).'
            if guidanceCount>0 then summary=summary..'\nEditing guidance for '..guidanceCount..' photos. Develop settings stay unchanged.' end
            if not apply then Dialogs.message(label..' — validation passed',summary,'info'); return end
            if Dialogs.confirm(label..' — apply results?',summary..'\nOnly explicit validated corrections remove keywords or replace existing text. Test on backed-up catalogue first.','Apply','Cancel')~='ok' then return end
            progress=Progress{title=label..' — importing results',functionContext=context}
            progress:setCancelable(false)
            local function stage(caption,portion,yieldNow)
                progress:setCaption(caption)
                progress:setPortionComplete(portion,100)
                if yieldNow then Tasks.yield() end
            end
            stage('Preparing audit and recovery records',0,true)
            local autoAudit
            local autoCount=0
            for _,e in ipairs(plan) do for _ in pairs(e.autoPaths) do autoCount=autoCount+1 end end
            if autoCount>0 then
                autoAudit=Paths.child(dir,'auto-attributes-'..(import 'LrUUID').generateUUID()..'.csv')
                local file=assert(io.open(autoAudit,'wb'))
                local function row(values)
                    local out={}
                    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
                    assert(file:write(table.concat(out,',')..'\n'))
                end
                row({'BatchID','PhotoID','KeywordPath','Decision','Evidence'})
                for _,e in ipairs(plan) do for path,a in pairs(e.autoPaths) do row({batch,e.result.PhotoID,path,a.decision,a.evidence}) end end
                assert(file:close())
            end
            local auditPath
            if removed>0 then
                local UUID=import 'LrUUID'
                auditPath=Paths.child(dir,'corrections-'..UUID.generateUUID()..'.csv')
                local audit=assert(io.open(auditPath,'wb'))
                local function writeRow(values)
                    local out={}
                    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
                    assert(audit:write(table.concat(out,',')..'\r\n'))
                end
                writeRow({'BatchID','PhotoID','PhotoUUID','RemovedPath','ReplacementPath','Reason','ReplacementPreviouslyAssigned'})
                for _,e in ipairs(plan) do
                    local added={}
                    for _,k in ipairs(e.keys) do added[k.localIdentifier]=true end
                    for _,c in ipairs(e.corrections) do
                        writeRow({batch,e.result.PhotoID,e.result.PhotoUUID,c.path,c.replacement,c.reason,tostring(not added[c.new.localIdentifier])})
                    end
                end
                assert(audit:close())
            end
            local textAuditPath
            if textCount>0 then
                local UUID=import 'LrUUID'
                textAuditPath=Paths.child(dir,'text-corrections-'..UUID.generateUUID()..'.csv')
                local audit=assert(io.open(textAuditPath,'wb'))
                local function writeRow(values)
                    local out={}
                    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
                    assert(audit:write(table.concat(out,',')..'\r\n'))
                end
                writeRow({'BatchID','PhotoID','PhotoUUID','Field','OriginalText','ReplacementText','CorrectionType','Reason'})
                for _,e in ipairs(plan) do
                    for _,c in pairs(e.textCorrections) do
                        writeRow({batch,c.PhotoID,c.PhotoUUID,c.Field,c.OriginalText,c.ReplacementText,c.CorrectionType,c.Reason})
                    end
                end
                assert(audit:close())
            end
            local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
            local targets={}
            for _,e in ipairs(plan) do targets[#targets+1]=e.photo end
            local journal=recovery.prepare(dir,targets,'Classification '..batch)
            local definitions={}
            local function indexKeywords()
                local index={}
                local function walk(k,parent)
                    local path=parent and parent..'|'..k:getName() or k:getName()
                    assert(not index[path],'Duplicate keyword path: '..path)
                    index[path]=k
                    for _,c in ipairs(k:getChildren()) do walk(c,path) end
                end
                for _,k in ipairs(catalog:getKeywords()) do walk(k,nil) end
                return index
            end
            stage('Planning keyword creation',10,true)
            local initial=indexKeywords()
            local required={}
            for _,e in ipairs(plan) do
                for path in pairs(e.autoPaths) do
                    local q=path
                    while q and not initial[q] do
                        required[q]=true
                        q=q:match('^(.*)|[^|]+$')
                    end
                    assert(q,'Missing managed root')
                end
            end
            local ordered={}
            for path in pairs(required) do ordered[#ordered+1]=path end
            table.sort(ordered,function(a,b)
                local _,ad=a:gsub('|','')
                local _,bd=b:gsub('|','')
                if ad~=bd then return ad<bd end
                return a<b
            end)
            local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
            for i,path in ipairs(ordered) do
                stage('Creating keyword '..i..' of '..#ordered,15+20*(i-1)/#ordered,true)
                layout.gate(catalog,'Create classification keyword',function()
                    recovery.verifyBefore(journal)
                    local live=indexKeywords()
                    assert(not live[path],'Keyword appeared after confirmation: '..path)
                    local parent,name=path:match('^(.*)|([^|]+)$')
                    local p=assert(live[parent],'Missing parent: '..parent)
                    if initial[parent] then assert(p.localIdentifier==initial[parent].localIdentifier,'Parent changed')
                    else assert(tostring(p.localIdentifier)==definitions[parent],'New parent changed') end
                    for _,k in ipairs(p:getChildren()) do assert(k:getName():lower()~=name:lower(),'Case-conflicting keyword') end
                    assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',p,false),'Keyword creation failed: '..path)
                end)
                local k=assert(indexKeywords()[path],'New keyword missing: '..path)
                definitions[path]=tostring(k.localIdentifier)
            end
            stage('Revalidating before catalogue write',35,true)
            local ran=false
            local result=catalog:withWriteAccessDo('Apply Shoot Agent results',function()
                recovery.verifyBefore(journal)
                local fresh,b=validate(dir,catalog,resultDir,definitions,function(c,f) stage(c,35+20*f,false) end,allowedPhotos)
                assert(b==batch and #fresh==#plan,'Batch changed')
                -- Reject changes to the result proposals after confirmation.
                for i,e in ipairs(fresh) do
                    local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
                    local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
                    assert((e.newLocation==nil)==(plan[i].newLocation==nil) and e.locationPath==plan[i].locationPath,'Location plan changed')
                    if e.newLocation then assert(location.same(e.oldLocation,plan[i].oldLocation) and location.same(e.newLocation,plan[i].newLocation),'Location plan changed') end
                    assert((e.newColour==nil)==(plan[i].newColour==nil),'Colour plan changed')
                    if e.newColour then assert(colour.same(e.oldColour,plan[i].oldColour) and colour.same(e.newColour,plan[i].newColour),'Colour plan changed') end
                    assert((e.newIntent==nil)==(plan[i].newIntent==nil),'Intent plan changed')
                    if e.newIntent then assert(intent.same(e.oldIntent,plan[i].oldIntent) and intent.same(e.newIntent,plan[i].newIntent),'Intent plan changed') end
                    assert(state.same(e.saved,plan[i].saved),'Classification state changed after confirmation')
                    assert(e.oldLedger==plan[i].oldLedger and issues.pack(e.reviewRecords)==issues.pack(plan[i].reviewRecords),'Review issue plan changed after confirmation')
                    assert(assessment.same(e.oldAssessment,plan[i].oldAssessment),'AI assessment changed after confirmation')
                    assert((e.assessment==nil)==(plan[i].assessment==nil),'Assessment plan changed')
                    if e.assessment then assert(assessment.same(e.assessment,plan[i].assessment),'Assessment plan changed') end
                    assert(e.oldLabel==plan[i].oldLabel and e.pick==plan[i].pick,'Colour label or pick flag changed after confirmation')
                    for k,v in pairs(e.result) do assert(plan[i].result[k]==v,'Results changed') end
                    local a,z={},{}
                    for _,k in ipairs(e.keys) do a[tostring(k.localIdentifier)]=true end
                    for _,k in ipairs(plan[i].keys) do z[tostring(k.localIdentifier)]=true end
                    assert(signature(a)==signature(z),'Keyword plan changed')
                    for _,field in ipairs({'Title','Caption'}) do
                        local a,b=e.textCorrections[field],plan[i].textCorrections[field]
                        assert((a==nil)==(b==nil),'Text correction plan changed')
                        if a then for k,v in pairs(a) do assert(b[k]==v,'Text correction plan changed') end end
                    end
                    assert(signature(e.skipped)==signature(plan[i].skipped),'Suppressed parents changed')
                    assert(signature(e.autoPaths)==signature(plan[i].autoPaths),'Automatic attribute plan changed')
                    for path,a in pairs(e.autoPaths) do
                        local old=plan[i].autoPaths[path]
                        assert((a.decision==old.decision or (old.decision=='create' and a.decision=='existing' and definitions[path])) and a.evidence==old.evidence and a.dynamic==old.dynamic and ((not a.parent and not old.parent) or (a.parent and old.parent and a.parent.localIdentifier==old.parent.localIdentifier) or (a.parent and not old.parent and definitions[path:match('^(.*)|[^|]+$')]==tostring(a.parent.localIdentifier))),'Automatic attribute evidence or parent changed')
                    end
                    assert(#e.corrections==#plan[i].corrections,'Correction plan changed')
                    for j,c in ipairs(e.corrections) do
                        local old=plan[i].corrections[j]
                        assert(c.path==old.path and c.replacement==old.replacement and c.reason==old.reason and c.old.localIdentifier==old.old.localIdentifier and c.new.localIdentifier==old.new.localIdentifier,'Correction plan changed')
                    end
                end
                local created=indexKeywords()
                for i,e in ipairs(fresh) do
                    stage('Applying metadata '..i..' of '..#fresh,55+20*(i-1)/#fresh,false)
                    local p,r=e.photo,e.result
                    for path in pairs(e.autoPaths) do
                        p:addKeyword(assert(created[path],'Keyword missing after creation: '..path))
                    end
                    if r.Title~='' then p:setRawMetadata('title',r.Title) end
                    if r.Caption~='' then p:setRawMetadata('caption',r.Caption) end
                    for field,c in pairs(e.textCorrections) do p:setRawMetadata(field:lower(),c.ReplacementText) end
                    if e.assessment then assessment.write(p,e.assessment,os.date('%Y-%m-%d')) end
                    for _,k in ipairs(e.keys) do p:addKeyword(k) end
                    for _,c in ipairs(e.corrections) do p:removeKeyword(c.old) end
                    if e.newLocation then dofile(Paths.child(_PLUGIN.path,'Location.lua')).write(p,e.newLocation) end
                    if e.newIntent then dofile(Paths.child(_PLUGIN.path,'Intent.lua')).write(p,e.newIntent) end
                    if e.newColour then colour.write(p,e.newColour) end
                    issues.write(p,e.reviewRecords)
                    p:setPropertyForPlugin(_PLUGIN,'batchHistory',state.append(e.saved,batch))
                    p:setPropertyForPlugin(_PLUGIN,'classifiedBatch',batch)
                    if enrichment~='' then p:setPropertyForPlugin(_PLUGIN,'aiEnrichmentVersion',enrichment) end
                    if e.eligible and e.oldLabel~='green' then p:setRawMetadata('colorNameForLabel','green') end
                end
                ran=true
            end)
            assert(ran and (result=='executed' or result==nil),'Write gate did not execute')
            stage('Verifying committed metadata',75,true)
            local postOK,postErr=Tasks.pcall(function()
            if auditPath then
                -- Verify direct assignment state after committed write, before marking audit applied.
                for _,e in ipairs(plan) do
                    local present={}
                    for _,k in ipairs(e.photo:getRawMetadata('keywords') or {}) do present[k.localIdentifier]=true end
                    for _,c in ipairs(e.corrections) do
                        assert(not present[c.old.localIdentifier] and present[c.new.localIdentifier],'Correction verification failed; inspect audit before retrying')
                    end
                end
                local marker=assert(io.open(auditPath..'.applied','wb'))
                assert(marker:write(batch..'\n')); assert(marker:close())
                summary=summary..'\nCorrection audit: '..auditPath
            end
            if textAuditPath then
                for _,e in ipairs(plan) do
                    for field,c in pairs(e.textCorrections) do
                        assert(str(e.photo:getFormattedMetadata(field:lower()))==c.ReplacementText,'Text correction verification failed; inspect audit before retrying')
                    end
                end
                local marker=assert(io.open(textAuditPath..'.applied','wb'))
                assert(marker:write(batch..'\n')); assert(marker:close())
                summary=summary..'\nText correction audit: '..textAuditPath
            end
            local collectionOK,collectionErr=Tasks.pcall(function()
                for i,e in ipairs(plan) do
                    stage('Checking photograph '..i..' of '..#plan,76+9*(i-1)/#plan,true)
                    local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
                    if e.newLocation then
                        local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
                        assert(location.same(location.read(e.photo),e.newLocation),'Location verification failed')
                    end
                    if e.newIntent then assert(intent.same(intent.read(e.photo),e.newIntent),'Intent verification failed') end
                    if e.newColour then assert(colour.same(colour.read(e.photo),e.newColour),'Colour verification failed') end
                    assert(issues.read(e.photo)==issues.pack(e.reviewRecords),'Review ledger verification failed')
                    if #e.resolutions>0 then
                        local present={}
                        for _,k in ipairs(e.photo:getRawMetadata('keywords') or {}) do
                            local function pathOf(keyword)
                                local parent=keyword:getParent()
                                return parent and pathOf(parent)..'|'..keyword:getName() or keyword:getName()
                            end
                            present[pathOf(k)]=true
                        end
                        for _,c in ipairs(e.resolutions) do
                            assert(present[c.ConfirmedKeyword],'Resolution keyword verification failed')
                            for _,r in ipairs(e.reviewRecords) do
                                if r.key==c.IssueKey and r.incorrect~='' then assert(not present[r.incorrect],'Incorrect keyword still assigned after resolution') end
                            end
                        end
                    end
                    for _,k in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
                        assert(str(e.photo:getPropertyForPlugin(_PLUGIN,k))==e.reviewSummary[k],'Review summary verification failed: '..k)
                    end
                    if e.assessment then
                        local stored=assessment.read(e.photo,e.assessment.editingGuidance~=nil)
                        for k,v in pairs(e.assessment) do assert(stored[k]==v,'AI assessment verification failed: '..k) end
                    end
                end
                if autoAudit then
                    for _,e in ipairs(plan) do
                        local present={}
                        for _,k in ipairs(e.photo:getRawMetadata('keywords') or {}) do
                            local function pathOf(keyword)
                                local parent=keyword:getParent()
                                return parent and pathOf(parent)..'|'..keyword:getName() or keyword:getName()
                            end
                            present[pathOf(k)]=true
                        end
                        for path in pairs(e.autoPaths) do assert(present[path],'Automatic keyword verification failed: '..path) end
                    end
                    local marker=assert(io.open(autoAudit..'.applied','wb'))
                    assert(marker:write(batch..'\n')); assert(marker:close())
                    summary=summary..'\n'..autoCount..' automatic keyword assignments; audit: '..autoAudit
                end
                stage('Finalising recovery journal',85,true)
                recovery.finish(journal)
                local photos={}
                for _,e in ipairs(plan) do
                    assert(e.photo:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Imported batch marker missing')
                    photos[#photos+1]=e.photo
                end
                stage('Updating Lightroom collections',88,true)
                local collections=dofile(Paths.child(_PLUGIN.path,'BatchCollections.lua'))
                collections.ensure(catalog,{[batch]=photos},{[batch]=collections.timestamp(dir,batch)})
                dofile(Paths.child(_PLUGIN.path,'RefreshGenreMembership.lua')).refresh(catalog,photos)
                dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua')).refresh(catalog,photos)
            end)
            assert(collectionOK,tostring(collectionErr))
            end)
            stage('Generating verification ZIP',94,true)
            local verificationOK,verification=Tasks.pcall(function()
                return dofile(Paths.child(_PLUGIN.path,'VerificationExport.lua')).run(catalog,dir,resultDir,batch,plan,postOK and 'Applied' or 'Applied; verification warning',postOK and '' or tostring(postErr),context)
            end)
            stage('Import finished',100,false)
            progress:done()
            if verificationOK then
                summary=summary..'\nVerification ZIP: '..verification
                local Shell=import 'LrShell'
                Shell.revealInShell(verification)
            else
                summary=summary..'\nVerification export failed: '..tostring(verification)
            end
            if postOK and verificationOK then
                Dialogs.message(label..' — results applied',summary..'\nBatch collection verified; existing migration queues refreshed.','info')
            else
                Dialogs.message(label..' — results applied; verification warning',summary..
                    '\nMetadata already applied. Do not reimport. Inspect the verification warning and recovery journal before any further changes. Use Manage Collections only for collection failures.\n'..tostring(postErr or verification),'warning')
            end
            end)
        end)
        if not ok then Dialogs.message(label..' — results failed',tostring(err),'critical') end
    end)
end
return M

