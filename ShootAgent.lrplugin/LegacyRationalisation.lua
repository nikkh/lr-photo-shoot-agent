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
local spec=dofile(Paths.child(_PLUGIN.path,'KeywordSpec.lua'))
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
local function scan(catalog,progress)
    local index,ids,folded={}, {}, {}
    local roots={['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHAT']=true,['~ATTRIBUTE']=true}
    local function check() if progress:isCanceled() then error('Audit cancelled') end end
    local function walk(k,parent,ancestors)
        check()
        local name=k:getName()
        if name=='~WHO' or name=='~Pets' or name=='~Relationship' or k:getAttributes().keywordType=='person' then return end
        local path=parent and parent..'|'..name or name
        assert(not index[path],'Duplicate keyword path')
        local children=k:getChildren()
        local a=k:getAttributes()
        local record={path=path,id=k.localIdentifier,ancestors=ancestors,children=#children,direct=0,inclusive=0,export=tostring(a.includeOnExport)}
        index[path]=record; ids[record.id]=record
        folded[path:lower()]=(folded[path:lower()] or 0)+1
        local nextAncestors={}
        for _,v in ipairs(ancestors) do nextAncestors[#nextAncestors+1]=v end
        nextAncestors[#nextAncestors+1]=record
        for _,child in ipairs(children) do walk(child,path,nextAncestors) end
    end
    for _,k in ipairs(catalog:getKeywords()) do if roots[k:getName()] then walk(k,nil,{}) end end
    local mappings={}
    for _,m in ipairs(spec.mappings) do
        local r={source=m[1],target=m[2],action=m[3],overlap=0,missing=0}
        mappings[#mappings+1]=r
    end
    local photos=catalog:getAllPhotos()
    for i,p in ipairs(photos) do
        check()
        local direct,inclusive={},{}
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            local r=ids[k.localIdentifier]
            if r then
                direct[r.path]=true; inclusive[r.path]=true
                for _,a in ipairs(r.ancestors) do inclusive[a.path]=true end
            end
        end
        for path in pairs(direct) do index[path].direct=index[path].direct+1 end
        for path in pairs(inclusive) do index[path].inclusive=index[path].inclusive+1 end
        for _,m in ipairs(mappings) do
            if direct[m.source] then
                if direct[m.target] then m.overlap=m.overlap+1 else m.missing=m.missing+1 end
            end
        end
        if i%50==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    return index,folded,mappings,#photos
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Legacy keyword audit',function(context)
            local root=prefs.batchRoot
            if type(root)~='string' or Files.exists(root)~='directory' then
                local chosen=Dialogs.runOpenPanel{title='Choose audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
                if not chosen then return end
                root=chosen[1]
            end
            local progress=Progress{title='Photo Shoot Agent — legacy keyword audit',functionContext=context}
            progress:setCancelable(true)
            local index,folded,mappings,count=scan(App.activeCatalog(),progress)
            progress:done()
            local dir=Paths.child(root,'LegacyAudit-'..os.date('%Y%m%d-%H%M%S')..'-'..UUID.generateUUID():sub(1,8))
            assert(not Files.exists(dir) and Files.createAllDirectories(dir),'Cannot create audit folder')
            local f=assert(io.open(Paths.child(dir,'legacy-mappings.csv'),'wb'))
            row(f,{'SourcePath','DestinationPath','MappingAction','SourceDirectCount','SourceInclusiveCount','DestinationDirectCount','DirectOverlap','SourceWithoutDestination','SourceChildren','SourceIncludeOnExport','DestinationIncludeOnExport','Assessment'})
            for _,m in ipairs(mappings) do
                local src,dst=index[m.source],index[m.target]
                local assessment='REVIEW'
                if not src then assessment='SOURCE ABSENT'
                elseif src.inclusive==0 then assessment='UNUSED SOURCE'
                elseif not dst and m.target~='' then assessment='DESTINATION MISSING'
                elseif folded[m.source:lower()]~=1 or (dst and folded[m.target:lower()]~=1) then assessment='CASE CONFLICT'
                elseif dst and src.direct>0 and m.missing==0 then assessment='ALL DIRECT ASSIGNMENTS COVERED — REVIEW SEMANTICS'
                elseif dst and m.overlap>0 then assessment='PARTIALLY COVERED'
                end
                row(f,{m.source,m.target,m.action,src and src.direct or 0,src and src.inclusive or 0,dst and dst.direct or 0,m.overlap,m.missing,src and src.children or 0,src and src.export or '',dst and dst.export or '',assessment})
            end
            assert(f:close())
            f=assert(io.open(Paths.child(dir,'keyword-usage.csv'),'wb'))
            row(f,{'KeywordPath','DirectPhotoCount','InclusivePhotoCount','ChildCount','IncludeOnExport','CaseConflict'})
            local paths={}
            for path in pairs(index) do paths[#paths+1]=path end
            table.sort(paths)
            for _,path in ipairs(paths) do
                local r=index[path]
                row(f,{path,r.direct,r.inclusive,r.children,r.export,tostring(folded[path:lower()]~=1)})
            end
            assert(f:close())
            local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
            assert(marker:write('Read-only legacy audit\nCatalogue records: '..count..'\nKeyword paths: '..#paths..'\nNo catalogue metadata changed.\n'))
            assert(marker:close())
            Shell.revealInShell(dir)
        end)
    end)
    if not ok then Dialogs.message('Legacy keyword audit failed',tostring(err),'critical') end
end)
