local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local UUID=import 'LrUUID'
local Shell=import 'LrShell'
local prefs=import 'LrPrefs'.prefsForPlugin()
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local sources={'DSLR','Phone','Unknown'}
local prefix='~PHOTOGRAPHY|~Type of Camera|'
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Camera retirement preflight',function(context)
            local catalog=App.activeCatalog()
            local root=prefs.batchRoot
            if type(root)~='string' or Files.exists(root)~='directory' then
                local chosen=Dialogs.runOpenPanel{title='Choose camera audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not chosen then return end
                root=chosen[1]
            end
            local index=recovery.keywordIndex(catalog)
            local ids={}
            for _,name in ipairs(sources) do
                local k=index[prefix..name]
                if k then ids[k.localIdentifier]=name end
            end
            local progress=Progress{title='Checking native camera metadata',functionContext=context}
            progress:setCancelable(true)
            local photos=catalog:getAllPhotos()
            local groups,counts,exceptions={}, {}, {}
            local missing,overlap,onlyLegacy,affected=0,0,0,0
            for i,p in ipairs(photos) do
                assert(not progress:isCanceled(),'Audit cancelled')
                local names,other={},0
                for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                    local name=ids[k.localIdentifier]
                    if name then names[#names+1]=name else other=other+1 end
                end
                if #names>0 then
                    affected=affected+1
                    local model=p:getFormattedMetadata('cameraModel') or ''
                    model=model:match('^%s*(.-)%s*$')
                    local hasModel=model~='' and model:lower()~='unknown' and model~='—' and model~='-'
                    local format=p:getRawMetadata('fileFormat') or ''
                    if not hasModel then missing=missing+1 end
                    if #names>1 then overlap=overlap+1 end
                    if other==0 then onlyLegacy=onlyLegacy+1 end
                    for _,name in ipairs(names) do
                        counts[name]=(counts[name] or 0)+1
                        local key=name..'\0'..model..'\0'..format
                        local g=groups[key]
                        if not g then g={name=name,model=model,format=format,n=0,missing=not hasModel}; groups[key]=g end
                        g.n=g.n+1
                    end
                    if not hasModel or #names>1 or other==0 then
                        table.sort(names)
                        exceptions[#exceptions+1]={p.localIdentifier,p:getRawMetadata('uuid') or '',table.concat(names,'; '),model,format,tostring(not hasModel),tostring(#names>1),tostring(other==0)}
                    end
                end
                if i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
            end
            progress:done()
            local dir=Paths.child(root,'CameraRetirement-'..os.date('%Y%m%d-%H%M%S')..'-'..UUID.generateUUID():sub(1,8))
            assert(not Files.exists(dir) and Files.createAllDirectories(dir),'Cannot create audit folder')
            local f=assert(io.open(Paths.child(dir,'camera-models.csv'),'wb'))
            row(f,{'LegacyCategory','NativeCameraModel','FileFormat','DirectAssignments','MissingNativeModel'})
            local keys={}
            for k in pairs(groups) do keys[#keys+1]=k end
            table.sort(keys)
            for _,k in ipairs(keys) do local g=groups[k]; row(f,{g.name,g.model,g.format,g.n,tostring(g.missing)}) end
            assert(f:close())
            f=assert(io.open(Paths.child(dir,'camera-exceptions.csv'),'wb'))
            row(f,{'PhotoID','PhotoUUID','LegacyCategories','NativeCameraModel','FileFormat','MissingNativeModel','MultipleLegacyCategories','NoOtherDirectKeywords'})
            for _,r in ipairs(exceptions) do row(f,r) end
            assert(f:close())
            f=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
            assert(f:write('Read-only camera retirement audit\nAffected photographs: '..affected..'\nDSLR assignments: '..(counts.DSLR or 0)..'\nPhone assignments: '..(counts.Phone or 0)..'\nUnknown assignments: '..(counts.Unknown or 0)..'\nMissing native model: '..missing..'\nMultiple legacy categories: '..overlap..'\nNo other direct keywords: '..onlyLegacy..'\nNo catalogue changes.\n'))
            assert(f:close())
            Shell.revealInShell(dir)
        end)
    end)
    if not ok then Dialogs.message('Camera retirement preflight failed',tostring(err),'critical') end
end)
