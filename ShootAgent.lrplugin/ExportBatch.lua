local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local Export=import 'LrExportSession'
local UUID=import 'LrUUID'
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
            local photos=catalog:getTargetPhotos()
            if #photos==0 then Dialogs.message(label,'Select photographs first.','info'); return end
            if Dialogs.confirm(label..' — export batch?',
                'Export '..#photos..' selected catalogue records with rendered JPEGs, existing titles, captions, keywords and GPS where available. Keep the batch private. No catalogue changes.',
                'Export','Cancel')~='ok' then return end
            local chosen=Dialogs.runOpenPanel{title='Choose batch destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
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
            assert(manifest:flush())
            local progress=Progress{title=label..' — exporting batch',functionContext=context}
            progress:setCancelable(true)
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
            local metadata=open('metadata.csv')
            local assignments=open('assignments.csv')
            local errors=open('errors.csv')
            row(metadata,{'PhotoID','PhotoUUID','Filename','VirtualCopy','CaptureDate','Camera','Lens','FocalLength','Aperture','ShutterSpeed','ISO','FileType','Rating','Title','Caption','Latitude','Longitude','PreviewPath','Status'})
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
                assert(id:match('^%d+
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
                local relative,status='','SKIPPED'
                if rendered[id] then relative='previews/'..id..'.jpg'; status='EXPORTED' end
                if status=='EXPORTED' then exported=exported+1 else skipped=skipped+1 end
                row(metadata,{id,uuid,str(fmt('fileName')),str(raw('isVirtualCopy')),str(raw('dateTimeOriginalISO8601')),
                    str(fmt('cameraModel')),str(fmt('lens')),str(fmt('focalLength')),str(fmt('aperture')),
                    str(fmt('shutterSpeed')),str(fmt('isoSpeedRating')),str(raw('fileFormat')),str(raw('rating')),
                    str(fmt('title')),str(fmt('caption')),lat,lon,relative,status})
                local assigned={}
                for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                    local path=byId[k.localIdentifier]
                    if path and not assigned[path] then row(assignments,{id,path}); assigned[path]=true end
                end
                progress:setPortionComplete(i,#photos)
                Tasks.yield()
            end
            check()
            row(manifest,{'ExportedCount',exported}); row(manifest,{'SkippedCount',skipped})
            row(manifest,{'OptionalMetadataErrors',optionalErrors})
            for _,f in ipairs({manifest,metadata,assignments,keywords,errors}) do assert(f:flush()) end
            -- Delete only the dedicated render scratch directory; never a source path.
            assert(Files.delete(scratch),'Cannot remove temporary render directory; batch incomplete')
            local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
            assert(marker:write(label..'\nBatchID: '..batch..'\nExported: '..exported..'\nSkipped: '..skipped..'\n'))
            assert(marker:close())
            progress:done()
            Dialogs.message(label..' — batch exported',exported..' previews; '..skipped..' skipped; '..optionalErrors..' optional metadata errors.\n'..dir,'info')
        end)
    end)
    if not ok then Dialogs.message(label..' — batch export failed',tostring(err),'critical') end
end)
) and not expected[id],'Invalid or duplicate photo ID')
                expected[id]=true
                if p:getRawMetadata('isVideo')==true then
                    row(errors,{id,'preview','Video not supported in schema 1'})
                else
                    stills[#stills+1]=p
                    expected[id]='render'
                end
            end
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
                    local success,path=rendition:waitForRender()
                    check()
                    if success then
                        local target=Paths.child(previews,id..'.jpg')
                        assert(not Files.exists(target),'Preview already exists')
                        assert(Files.move(path,target),'Cannot move rendered preview')
                        assert(Files.exists(target),'Preview missing after render')
                        rendered[id]=true
                    else row(errors,{id,'preview',label..': '..tostring(path)}) end
                end
                check()
                for _,p in ipairs(stills) do
                    local id=tostring(p.localIdentifier)
                    assert(attempted[id],'Export session ended before all renditions were returned; batch incomplete')
                end
            end
            local exported,skipped=0,0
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
                local relative,status='','SKIPPED'
                if rendered[id] then relative='previews/'..id..'.jpg'; status='EXPORTED' end
                if status=='EXPORTED' then exported=exported+1 else skipped=skipped+1 end
                row(metadata,{id,uuid,str(fmt('fileName')),str(raw('isVirtualCopy')),str(raw('dateTimeOriginalISO8601')),
                    str(fmt('cameraModel')),str(fmt('lens')),str(fmt('focalLength')),str(fmt('aperture')),
                    str(fmt('shutterSpeed')),str(fmt('isoSpeedRating')),str(raw('fileFormat')),str(raw('rating')),
                    str(fmt('title')),str(fmt('caption')),lat,lon,relative,status})
                local assigned={}
                for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                    local path=byId[k.localIdentifier]
                    if path and not assigned[path] then row(assignments,{id,path}); assigned[path]=true end
                end
                progress:setPortionComplete(i,#photos)
                Tasks.yield()
            end
            check()
            row(manifest,{'ExportedCount',exported}); row(manifest,{'SkippedCount',skipped})
            row(manifest,{'OptionalMetadataErrors',optionalErrors})
            for _,f in ipairs({manifest,metadata,assignments,keywords,errors}) do assert(f:flush()) end
            -- Delete only the dedicated render scratch directory; never a source path.
            assert(Files.delete(scratch),'Cannot remove temporary render directory; batch incomplete')
            local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
            assert(marker:write(label..'\nBatchID: '..batch..'\nExported: '..exported..'\nSkipped: '..skipped..'\n'))
            assert(marker:close())
            progress:done()
            Dialogs.message(label..' — batch exported',exported..' previews; '..skipped..' skipped; '..optionalErrors..' optional metadata errors.\n'..dir,'info')
        end)
    end)
    if not ok then Dialogs.message(label..' — batch export failed',tostring(err),'critical') end
end)
