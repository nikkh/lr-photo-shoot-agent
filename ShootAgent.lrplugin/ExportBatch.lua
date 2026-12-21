local capturedSelection=...
local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local Export=import 'LrExportSession'
local UUID=import 'LrUUID'
local Shell=import 'LrShell'
local Date=import 'LrDate'
local function quote(s) return "'"..s:gsub("'", "'\\''").."'" end
local function hasGPS(gps)
    return type(gps)=='table' and type(gps.latitude)=='number' and type(gps.longitude)=='number'
end
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
Tasks.startAsyncTask(function()
    local label='Photo Shoot Agent (version unavailable)'
    local ok,err=Tasks.pcall(function()
        local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
        local version=string.format('%d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
        label='Photo Shoot Agent '..version
        Context.callWithContext('Classification batch',function(context)
            local catalog=App.activeCatalog()
            local photos=capturedSelection or catalog:getTargetPhotos()
            if #photos==0 then Dialogs.message(label,'Select photographs first.','info'); return end
            local withGPS,withoutGPS,videos=0,0,0
            local missing={}
            for _,p in ipairs(photos) do
                if p:getRawMetadata('isVideo')==true then videos=videos+1
                else
                    local gps=p:getRawMetadata('gps')
                    if hasGPS(gps) then
                        withGPS=withGPS+1
                    else
                        withoutGPS=withoutGPS+1
                        missing[tostring(p.localIdentifier)]=true
                    end
                end
            end
            local locationMode,sharedLocality='context',''
            local summary=#photos..' selected; '..withGPS..' with GPS; '..withoutGPS..' without GPS; '..videos..' videos skipped.'
            if withoutGPS>0 then
                local Views=import 'LrView'
                local Binding=import 'LrBinding'
                local props=Binding.makePropertyTable(context)
                props.mode='context'
                props.locality=''
                local f=Views.osFactory()
                local result=Dialogs.presentModalDialog{
                    title=label..' — export batch',
                    contents=f:column{
                        bind_to_object=props,
                        spacing=f:control_spacing(),
                        f:static_text{title=summary},
                        f:static_text{title='For photographs without GPS:'},
                        f:popup_menu{value=Views.bind('mode'),items={
                            {title='Use existing metadata and shoot context',value='context'},
                            {title='All missing-GPS photographs share a known locality',value='shared'},
                            {title='Location unknown',value='unknown'},
                            {title='Location not applicable',value='notApplicable'},
                        }},
                        f:static_text{title='Shared locality (only if selected above):'},
                        f:edit_field{value=Views.bind('locality'),width_in_chars=48},
                        f:static_text{title='Do not use shared locality for unrelated locations.'},
                        f:static_text{title='Previews, metadata and GPS will be included. Keep batch private.'},
                    },
                    actionVerb='Export',
                }
                if result~='ok' then return end
                locationMode=props.mode
                if locationMode=='shared' then
                    sharedLocality=(props.locality or ''):match('^%s*(.-)%s*$')
                    assert(sharedLocality~='' and #sharedLocality<=512 and not sharedLocality:find('[\r\n%z]'),'Enter a valid shared capture locality')
                end
            elseif Dialogs.confirm(label..' — export batch?',summary..'\nExport rendered previews, metadata and GPS. Keep batch private. No catalogue changes.','Export','Cancel')~='ok' then return end
            local root=prefs.batchRoot
            if type(root)~='string' or Files.exists(root)~='directory' then root=nil end
            local chosen=Dialogs.runOpenPanel{title='Choose batch destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false,initialDirectory=root}
            if not chosen then return end
            local batch=UUID.generateUUID()
            local dir=Paths.child(chosen[1],'ShootBatch-'..os.date('%Y%m%d-%H%M%S')..'-'..batch:sub(1,8))
            local previews=Paths.child(dir,'previews')
            local scratch=Paths.child(dir,'render-temp')
            assert(not Files.exists(dir),'Batch folder exists')
            assert(Files.createAllDirectories(previews))
            assert(Files.createAllDirectories(scratch))
            local function open(name)
                local f=assert(io.open(Paths.child(dir,name),'wb'))
                context:addCleanupHandler(function() f:close() end)
                return f
            end
            local manifest=open('manifest.csv')
            row(manifest,{'Key','Value'})
            for _,r in ipairs({{'SchemaVersion','1'},{'PluginVersion',version},{'BatchID',batch},{'SelectedCount',#photos},{'PreviewMaxEdge',1600},{'Mode','auto'}}) do row(manifest,r) end
            local sourceNames={}
            for _,source in ipairs(catalog:getActiveSources()) do
                if type(source)~='string' and type(source.getName)=='function' then sourceNames[#sourceNames+1]=source:getName() end
            end
            row(manifest,{'SourceCollections',table.concat(sourceNames,' | ')})
            local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
            local studio=dofile(Paths.child(_PLUGIN.path,'StudioModel.lua'))
            row(manifest,{'AssessmentRubric','pilot-2'})
            row(manifest,{'EditingGuidanceSchema','1'})
            row(manifest,{'AssessmentResultHeader',assessment.guidedHeader})
            row(manifest,{'EditingGuidancePolicy',[[Complete all metadata classification as usual. Use AssessmentResultHeader for result-assessments.csv. Derive EditingGuidance afresh from each current preview, including reclassifications. Follow GuidanceStage in metadata.csv. For Editing advice (unlabelled), suggest a specific composition or crop decision and why. For Constructive critique (yellow or green), suggest one refinement to the current edit and why. If the frame works as it stands explain what to preserve. Use one short sentence, maximum 480 UTF-8 bytes, single line. Leave the field empty for all other stages. Keep guidance separate from keywords, captions, ratings and review issues.]]})
            row(manifest,{'EnrichmentVersion','enrichment-1'})
            row(manifest,{'AutoAttributeSchema','1'})
            row(manifest,{'DynamicKeywordSchema','1'})
            row(manifest,{'IntentSchema','1'})
            row(manifest,{'BotanicalPolicy',[[For plants and fungi omit incidental vegetation from new keyword suggestions. Keep meaningful framing or setting keywords without identification requests. Only seek identification for primary or significant secondary botanical subjects. In result-intent.csv append to Evidence one [Botanical subject: FULL_PATH] per broad botanical subject needing identification, replacing FULL_PATH with the exact pipe-separated ~WHAT keyword path. Otherwise append [Botanical: none]. Keep total Evidence within 1024 bytes. Preserve existing assignments.]]})
            row(manifest,{'ViewpointSchema','1'})
            row(manifest,{'LocationSchema','1'})
            row(manifest,{'ColourSchema','1'})
            row(manifest,{'RequiredResultSchema','2'})
            row(manifest,{'ReviewIssueSchema','1'})
            row(manifest,{'PlantReviewPolicy',[[For a significant plant that needs human identification, use Category Subject identification and a stable IssueKey starting identification.plant. in result-review-issues.csv. Leave ProposedKeyword and IncorrectKeyword empty to offer the plant picker. In Reason, name the plant or plant feature to check and explain the uncertainty in 220 UTF-8 bytes or fewer. Use the same key and reason only for matching questions. For an existing open or decided issue, preserve its key and status. Incidental vegetation does not need a plant review.]]})
            row(manifest,{'ReviewResolutionSchema','1'})
            row(manifest,{'ProcessingScope','Comprehensive classification and assessment'})
            row(manifest,{'LocationContextMode',locationMode})
            row(manifest,{'SharedLocalityForMissingGPS',sharedLocality})
            row(manifest,{'PreflightWithGPS',withGPS})
            row(manifest,{'PreflightWithoutGPS',withoutGPS})
            assert(manifest:flush())
            local progress=Progress{title=label..' — exporting batch',functionContext=context}
            progress:setCancelable(true)
            local started=Date.currentTime()
            progress:setCaption('Reading keyword hierarchy')
            progress:setPortionComplete(0,100)
            Tasks.yield()
            local function check() if progress:isCanceled() then error('Export cancelled; batch incomplete') end end
            local allowed={['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true,['~REVIEW']=true}
            local blocked={['~WHO']=true,['~Pets']=true,['~Relationship']=true}
            local byId,seenPaths={},{}
            local keywords=open('keywords.csv')
            row(keywords,{'KeywordPath','IncludeOnExport'})
            local function walk(k,parent,root)
                check()
                local name=k:getName()
                local attrs=k:getAttributes()
                if blocked[name] or attrs.keywordType=='person' or (root=='~WHAT' and name=='~Occasion') then return end
                if not parent and not allowed[name] then return end
                local path=parent and parent..'|'..name or name
                assert(not seenPaths[path],'Duplicate keyword path: '..path)
                seenPaths[path]=true
                byId[k.localIdentifier]=path
                row(keywords,{path,tostring(attrs.includeOnExport)})
                for _,child in ipairs(k:getChildren()) do walk(child,path,root or name) end
            end
            for _,k in ipairs(catalog:getKeywords()) do walk(k,nil,nil) end
            local keywordSeconds=Date.currentTime()-started
            progress:setPortionComplete(2,100)
            local state=dofile(Paths.child(_PLUGIN.path,'ClassificationState.lua'))
            -- Local snapshot only: never include historical review comments in upload ZIP.
            local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))
            local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
            local colour=dofile(Paths.child(_PLUGIN.path,'Colour.lua'))
            local colourFile=open('colour-state.csv')
            row(colourFile,{'PhotoID','imageColour','backgroundColour','secondaryColour'})
            local locationFile=open('location-state.csv')
            row(locationFile,{'PhotoID','country','state','city','location'})
            local intentFile=open('intent-state.csv')
            local intentHeader={'PhotoID'}
            for _,k in ipairs(intent.fields) do intentHeader[#intentHeader+1]=k end
            row(intentFile,intentHeader)
            local stateFile=open('classification-state.csv')
            local stateHeader={'PhotoID'}
            for _,k in ipairs(state.fields) do stateHeader[#stateHeader+1]=k end
            row(stateFile,stateHeader)
            local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
            local reviewSnapshot=open('review-state.csv')
            row(reviewSnapshot,{'PhotoID','Ledger'})
            local reviewContext=open('review-context.csv')
            row(reviewContext,{'PhotoID','IssueKey','Category','ProposedKeyword','IncorrectKeyword','Status','Reason'})
            local assessmentFile=open('assessment-state.csv')
            local assessmentHeader={'PhotoID'}
            for _,k in ipairs(assessment.guidedFields) do assessmentHeader[#assessmentHeader+1]=k end
            row(assessmentFile,assessmentHeader)
            local metadata=open('metadata.csv')
            local assignments=open('assignments.csv')
            local errors=open('errors.csv')
            row(metadata,{'PhotoID','PhotoUUID','Filename','VirtualCopy','CaptureDate','Camera','Lens','FocalLength','Aperture','ShutterSpeed','ISO','FileType','Rating','Title','Caption','Latitude','Longitude','PreviewPath','Status','GuidanceStage'})
            row(assignments,{'PhotoID','KeywordPath'})
            row(errors,{'PhotoID','Field','Error'})
            local optionalErrors=0
            local function get(p,id,accessor,key)
                local ok,val=Tasks.pcall(function() return p[accessor](p,key) end)
                if not ok then optionalErrors=optionalErrors+1; row(errors,{id,key,label..': '..tostring(val)}); return nil end
                return val
            end
            local function str(v) if v==nil then return '' end return tostring(v) end
            -- One export session for the entire selection, so Lightroom can
            -- aggregate AI-update warnings rather than prompting per image.
            local stills, expected, rendered, attempted = {}, {}, {}, {}
            for _,p in ipairs(photos) do
                check()
                local id=tostring(p.localIdentifier)
                assert(id:match('^%d+$') and not expected[id],'Invalid or duplicate photo ID')
                expected[id]=true
                if p:getRawMetadata('isVideo')==true then
                    row(errors,{id,'preview','Video not supported in schema 1'})
                else
                    stills[#stills+1]=p
                    expected[id]='render'
                end
            end
            local renderStart=Date.currentTime()
            local renderCount,waitTotal,waitMax=0,0,0
            progress:setCaption('Preparing preview rendering')
            Tasks.yield()
            if #stills>0 then
                local session=Export{photosToExport=stills,exportSettings={
                            LR_export_destinationType='specificFolder',LR_export_destinationPathPrefix=scratch,
                            LR_export_useSubfolder=false,LR_collisionHandling='rename',
                            LR_format='JPEG',LR_jpeg_quality=0.8,LR_export_colorSpace='sRGB',
                            LR_size_doConstrain=true,LR_size_resizeType='wh',LR_size_maxWidth=1600,
                            LR_size_maxHeight=1600,LR_size_units='pixels',LR_size_doNotEnlarge=true,
                            LR_reimportExportedPhoto=false,LR_minimizeEmbeddedMetadata=true,
                            LR_removeLocationMetadata=true,LR_removeFaceMetadata=true,
                            LR_outputSharpeningOn=false,LR_useWatermark=false,

                }}
                for _,rendition in session:renditions{stopIfCanceled=true} do
                    check()
                    local id=tostring(rendition.photo.localIdentifier)
                    assert(expected[id]=='render' and not attempted[id],'Unexpected or duplicate rendition photo ID')
                    attempted[id]=true
                    progress:setCaption('Rendering preview '..(renderCount+1)..' of '..#stills)
                    Tasks.yield()
                    local waitStart=Date.currentTime()
                    local success,path=rendition:waitForRender()
                    local elapsed=Date.currentTime()-waitStart
                    waitTotal=waitTotal+elapsed
                    waitMax=math.max(waitMax,elapsed)
                    check()
                    if success then
                        local target=Paths.child(previews,id..'.jpg')
                        assert(not Files.exists(target),'Preview already exists')
                        assert(Files.move(path,target),'Cannot move rendered preview')
                        assert(Files.exists(target),'Preview missing after render')
                        rendered[id]=true
                    else row(errors,{id,'preview',label..': '..tostring(path)}) end
                    renderCount=renderCount+1
                    progress:setPortionComplete(2+78*renderCount/#stills,100)
                    Tasks.yield()
                end
                check()
                for _,p in ipairs(stills) do
                    local id=tostring(p.localIdentifier)
                    assert(attempted[id],'Export session ended before all renditions were returned; batch incomplete')
                end
            end
            local renderSeconds=Date.currentTime()-renderStart
            local metadataStart=Date.currentTime()
            progress:setPortionComplete(80,100)
            progress:setCaption('Extracting photograph metadata')
            Tasks.yield()
            local exported,skipped=0,0
            local geoPoints={}
            local ids,uuids={},{}
            for i,p in ipairs(photos) do
                check()
                local id=tostring(p.localIdentifier)
                local uuid=p:getRawMetadata('uuid')
                assert(id:match('^%d+$') and type(uuid)=='string' and uuid~='', 'Missing stable identifier')
                assert(not ids[id] and not uuids[uuid],'Duplicate photo identifier')
                ids[id]=true; uuids[uuid]=true
                local function raw(key) return get(p,id,'getRawMetadata',key) end
                local function fmt(key) return get(p,id,'getFormattedMetadata',key) end
                local gps=raw('gps')
                local lat,lon='',''
                if type(gps)=='table' then lat=str(gps.latitude); lon=str(gps.longitude) end
                if raw('isVideo')~=true then
                    local nowMissing=not hasGPS(gps)
                    assert(nowMissing==(missing[id]==true),'GPS availability changed during export; please export again')
                end
                local relative,status='','SKIPPED'
                if rendered[id] then relative='previews/'..id..'.jpg'; status='EXPORTED' end
                if status=='EXPORTED' then
                    exported=exported+1
                    if hasGPS(gps) then geoPoints[#geoPoints+1]={id=id,latitude=gps.latitude,longitude=gps.longitude} end
                else skipped=skipped+1 end
                row(metadata,{id,uuid,str(fmt('fileName')),str(raw('isVirtualCopy')),str(raw('dateTimeOriginalISO8601')),
                    str(fmt('cameraModel')),str(fmt('lens')),str(fmt('focalLength')),str(fmt('aperture')),
                    str(fmt('shutterSpeed')),str(fmt('isoSpeedRating')),str(raw('fileFormat')),str(raw('rating')),
                    str(fmt('title')),str(fmt('caption')),lat,lon,relative,status,studio.stage(p)})
                local priorColour=colour.read(p)
                row(colourFile,{id,priorColour.imageColour,priorColour.backgroundColour,priorColour.secondaryColour})
                local priorLocation=location.read(p)
                local locationRow={id}
                for _,k in ipairs(location.fields) do locationRow[#locationRow+1]=priorLocation[k] end
                row(locationFile,locationRow)
                local priorIntent=intent.read(p)
                local intentRow={id}
                for _,k in ipairs(intent.fields) do intentRow[#intentRow+1]=priorIntent[k] end
                row(intentFile,intentRow)
                local saved=state.read(p)
                local stateRow={id}
                for _,k in ipairs(state.fields) do stateRow[#stateRow+1]=saved[k] end
                row(stateFile,stateRow)
                row(reviewSnapshot,{id,issues.read(p)})
                if status=='EXPORTED' then
                    for _,issue in ipairs(issues.load(p,saved)) do
                        if issue.status=='Open' or not issue.key:match('^legacy%-') then
                            row(reviewContext,{id,issue.key,issue.category,issue.proposed,issue.incorrect,issue.status,issue.status=='Open' and issue.reason or ''})
                        end
                    end
                end
                local priorAssessment=assessment.read(p,true)
                local assessmentRow={id}
                for _,k in ipairs(assessment.guidedFields) do assessmentRow[#assessmentRow+1]=priorAssessment[k] end
                row(assessmentFile,assessmentRow)
                local assigned={}
                for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                    local path=byId[k.localIdentifier]
                    if path and not assigned[path] then row(assignments,{id,path}); assigned[path]=true end
                end
                progress:setCaption('Extracting metadata '..i..' of '..#photos)
                progress:setPortionComplete(80+15*i/#photos,100)
                Tasks.yield()
            end
            check()
            local geoFile=open('geo-candidates.csv')
            row(geoFile,{'PhotoID','GeoNamesID','NearestSettlement','CountryCode','Admin1Code','Admin2Code','DistanceKm','FeatureCode','Status'})
            local geoPath=prefs.geoNamesFile
            local geoStatus='Not configured'
            if type(geoPath)=='string' and Files.exists(geoPath)=='file' and #geoPoints>0 then
                progress:setCaption('Resolving offline geographic candidates')
                local lookup=dofile(Paths.child(_PLUGIN.path,'GeoLookup.lua'))
                local geoOK,found=Tasks.pcall(function() local caching=dofile(Paths.child(_PLUGIN.path,'GeoCache.lua'))
                    local cache,signature=caching.load(geoPath)
                    local found=lookup.lookup(geoPath,geoPoints,function() check(); Tasks.yield() end,cache)
                    caching.save(geoPath,signature,cache,found)
                    return found end)
                check()
                if geoOK then
                    geoStatus='Candidate lookup completed'
                    for _,p in ipairs(geoPoints) do
                        local b=found[p.lookupKey] and found[p.lookupKey].best
                        if b then row(geoFile,{p.id,b.id,b.name,b.country,b.admin1,b.admin2,string.format('%.3f',b.km),b.feature,'Candidate only'})
                        else row(geoFile,{p.id,'','','','','','','','No candidate within 25 km'}) end
                    end
                else
                    geoStatus='Lookup failed'
                    row(errors,{'','GeoNames','Offline lookup failed: '..tostring(found)})
                end
            elseif #geoPoints==0 then geoStatus='No exported GPS photographs' end
            row(manifest,{'GeoLookupStatus',geoStatus})
            assert(geoFile:flush())
            row(manifest,{'ExportedCount',exported}); row(manifest,{'SkippedCount',skipped})
            row(manifest,{'OptionalMetadataErrors',optionalErrors})
            row(manifest,{'KeywordExtractionSeconds',string.format('%.2f',keywordSeconds)})
            row(manifest,{'PreviewRenderSeconds',string.format('%.2f',renderSeconds)})
            row(manifest,{'MetadataExtractionSeconds',string.format('%.2f',Date.currentTime()-metadataStart)})
            row(manifest,{'MeanRenditionWaitSeconds',string.format('%.2f',renderCount>0 and waitTotal/renderCount or 0)})
            row(manifest,{'MaxRenditionWaitSeconds',string.format('%.2f',waitMax)})
            for _,f in ipairs({manifest,metadata,assignments,keywords,errors,stateFile,assessmentFile,reviewSnapshot,reviewContext,intentFile,locationFile,colourFile}) do assert(f:flush()) end
            -- Delete only the dedicated render scratch directory; never a source path.
            assert(Files.delete(scratch),'Cannot remove temporary render directory; batch incomplete')
            local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
            assert(marker:write(label..'\nBatchID: '..batch..'\nExported: '..exported..'\nSkipped: '..skipped..'\n'))
            assert(marker:close())
            check()
            progress:setCaption('Creating upload ZIP')
            Tasks.yield()
            local zipStart=Date.currentTime()
            local archive=Paths.child(dir,Paths.leafName(dir)..'.zip')
            local partial=Paths.child(dir,'upload-partial.zip')
            assert(not Files.exists(archive) and not Files.exists(partial),'Archive already exists')
            local command='cd '..quote(dir)..' && /usr/bin/zip -q -r '..quote(partial)..' manifest.csv metadata.csv keywords.csv assignments.csv errors.csv review-context.csv intent-state.csv location-state.csv colour-state.csv geo-candidates.csv COMPLETE.txt previews'
            assert(Tasks.execute(command)==0,'ZIP creation failed; original batch folder retained: '..dir)
            local zipSeconds=Date.currentTime()-zipStart
            progress:setPortionComplete(98,100)
            progress:setCaption('Verifying upload ZIP')
            Tasks.yield()
            local verifyStart=Date.currentTime()
            assert(Tasks.execute('/usr/bin/unzip -tq '..quote(partial))==0,'ZIP integrity check failed; original batch retained: '..dir)
            check()
            assert(Files.move(partial,archive),'Cannot publish completed ZIP')
            assert(Files.exists(archive),'Completed ZIP missing')
            local verifySeconds=Date.currentTime()-verifyStart
            -- Final archive timings are local because the archive already exists.
            local timing=assert(io.open(Paths.child(dir,'export-timing.csv'),'wb'))
            row(timing,{'Stage','Seconds'})
            row(timing,{'ZIP creation',string.format('%.2f',zipSeconds)})
            row(timing,{'ZIP verification and publication',string.format('%.2f',verifySeconds)})
            row(timing,{'Total after progress initialization',string.format('%.2f',Date.currentTime()-started)})
            assert(timing:close())
            progress:setPortionComplete(100,100)
            prefs.batchRoot=chosen[1]
            prefs.lastBatchFolder=dir
            progress:done()
            Dialogs.message(label..' — batch exported',exported..' previews; '..skipped..' skipped; '..optionalErrors..' optional metadata errors.\nFinder will select the ZIP after OK.\n'..archive,'info')
            Shell.revealInShell(archive)
        end)
    end)
    if not ok then Dialogs.message(label..' — batch export failed',tostring(err),'critical') end
end)

