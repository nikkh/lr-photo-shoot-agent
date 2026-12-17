local M={}
local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local UUID=import 'LrUUID'
local Shell=import 'LrShell'
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
function M.run(all)
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            Context.callWithContext('Subject quality audit',function(context)
                local catalog=App.activeCatalog()
                local photos=all and catalog:getAllPhotos() or catalog:getTargetPhotos()
                assert(#photos>0,'No photographs')
                if all and Dialogs.confirm('Audit subject keyword assignments?',#photos..' catalogue records. Only private derived quality indicators will be written. No keywords or other photographic metadata changed.','Audit','Cancel')~='ok' then return end
                if not all then
                    q.refresh(catalog,photos)
                    return
                end
                local dest=Dialogs.runOpenPanel{title='Choose private quality audit report destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not dest then return end
                local path=Paths.child(dest[1],'SubjectQuality-'..UUID.generateUUID()..'.csv')
                local file=assert(io.open(path,'wb'))
                context:addCleanupHandler(function() file:close() end)
                row(file,{'PhotoID','ParentPath','Condition','AssignedDescendants','Reason'})
                local progress=Progress{title='Auditing subject keyword assignments',functionContext=context}
                progress:setCancelable(true)
                local processed,flagged=0,0
                for first=1,#photos,200 do
                    if progress:isCanceled() then break end
                    local reports={}
                    layout.gate(catalog,'Audit subject keyword group',function()
                        local index,ids=q.build(catalog)
                        for i=first,math.min(first+199,#photos) do
                            local p=photos[i]
                            if p:getRawMetadata('isVideo')~=true then
                                local flags,details,rows=q.compute(p,index,ids,q.overrides(catalog))
                                q.write(p,flags,details)
                                if #rows>0 then flagged=flagged+1 end
                                for _,r in ipairs(rows) do reports[#reports+1]={p.localIdentifier,r.path,r.kind,table.concat(r.descendants,'; '),r.note or ''} end
                            end
                            processed=processed+1
                        end
                    end)
                    for _,r in ipairs(reports) do row(file,r) end
                    progress:setPortionComplete(processed,#photos)
                    Tasks.yield()
                end
                assert(file:flush())
                progress:done()
                if processed==#photos then
                    local done=assert(io.open(path..'.complete','wb')); assert(done:write('Completed '..processed..' records\n')); assert(done:close())
                end
                Shell.revealInShell(path)
                Dialogs.message('Subject quality audit',processed..' of '..#photos..' records scanned; '..flagged..' with direct parent assignments. '..(processed==#photos and 'Complete.' or 'Cancelled; processed groups retained. Run again to complete.')..'\nReport: '..path,'info')
            end)
        end)
        if not ok then Dialogs.message('Subject quality audit failed',tostring(err)..'\nEarlier completed groups may have been refreshed; run audit again.','critical') end
    end)
end
return M

