local Tasks = import 'LrTasks'
local App = import 'LrApplication'
local Dialogs = import 'LrDialogs'
local Paths = import 'LrPathUtils'
local Files = import 'LrFileUtils'
local Progress = import 'LrProgressScope'
local Context = import 'LrFunctionContext'
local M = {}
local function split(path)
    local parent, name = path:match('^(.*)|([^|]+)$')
    return parent, name or path
end
local publicBranches = { ['~Genre']=true, ['~Technique']=true, ['~Approach']=true,
    ['~Framing']=true, ['~Treatment']=true, ['~Environment']=true,
    ['~Angle Of View']=true, ['~Effect']=true }
local function exportable(path)
    local branch = path:match('^~PHOTOGRAPHY|([^|]+)|')
    return publicBranches[branch] == true
end
local function safeMapping(m)
    return m[1] ~= m[2] and (m[3]=='COPY' or m[3]=='MOVE' or m[3]=='CONSOLIDATE')
end
local function scan(catalog)
    local exact, folded = {}, {}
    local function walk(k, parent)
        local name = k:getName()
        local path = parent and parent .. '|' .. name or name
        assert(not exact[path], 'Duplicate path: ' .. path)
        exact[path] = k
        local lower = path:lower()
        folded[lower] = folded[lower] or {}
        table.insert(folded[lower], path)
        for _, child in ipairs(k:getChildren()) do walk(child,path) end
    end
    for _, k in ipairs(catalog:getKeywords()) do
        local name = k:getName()
        if name == '~PHOTOGRAPHY' or name == '~CONTEXT' or name == '~WHAT' or name == '~ATTRIBUTE'
            or name:lower() == '~photography' or name:lower() == '~context' then walk(k,nil) end
    end
    return exact, folded
end
local function plan(spec, exact, folded)
    local rows, missing, blocked = {}, {}, {}
    for _, path in ipairs(spec.paths) do
        local parent = split(path)
        local hits = folded[path:lower()] or {}
        local status, detail
        if parent and blocked[parent] then
            status, detail = 'BLOCKED', 'Parent has a conflict'
        elseif #hits > 1 then
            status, detail = 'CONFLICT', 'Multiple case-insensitive matches'
        elseif exact[path] then
            local attrs = exact[path]:getAttributes()
            if attrs.keywordType == 'person' then
                status, detail = 'CONFLICT', 'Person-type keyword'
            else
                status, detail = 'EXISTS', ''
            end
        elseif #hits == 1 then
            status, detail = 'CASE_CONFLICT', hits[1]
        else
            status, detail = 'MISSING', ''
            missing[#missing+1] = path
        end
        if status ~= 'EXISTS' and status ~= 'MISSING' then blocked[path] = true end
        rows[#rows+1] = {path,status,detail,tostring(exportable(path))}
    end
    return rows,missing
end
local function row(f, fields)
    local out = {}
    for i,v in ipairs(fields) do out[i] = '"' .. tostring(v):gsub('"','""') .. '"' end
    assert(f:write(table.concat(out,',') .. '\r\n'))
end
local function report(context, label, header, rows, mode)
    local chosen = Dialogs.runOpenPanel { title='Choose report destination', canChooseFiles=false,
        canChooseDirectories=true, allowsMultipleSelection=false }
    if not chosen then return end
    local dir = Paths.child(chosen[1], 'ShootKeywords-' .. mode .. '-' .. os.date('%Y%m%d-%H%M%S'))
    assert(not Files.exists(dir),'Report folder already exists')
    assert(Files.createAllDirectories(dir),'Cannot create report folder')
    local f = assert(io.open(Paths.child(dir,'report.csv'),'wb'))
    context:addCleanupHandler(function() f:close() end)
    row(f,header)
    for _, r in ipairs(rows) do row(f,r) end
    assert(f:flush())
    local marker = assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
    assert(marker:write(label .. '\nRows: ' .. #rows .. '\n'))
    assert(marker:close())
    Dialogs.message(label .. ' — report complete',dir,'info')
end
function M.run(mode)
    Tasks.startAsyncTask(function()
        local label = 'Photo Shoot Agent (version unavailable)'
        local ok, err = Tasks.pcall(function()
            local info = dofile(Paths.child(_PLUGIN.path,'Info.lua'))
            local v = info.VERSION
            label = string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local spec = dofile(Paths.child(_PLUGIN.path,'KeywordSpec.lua'))
            Context.callWithContext('Keyword architecture',function(context)
                local catalog = App.activeCatalog()
                local exact,folded = scan(catalog)
                local rows,missing = plan(spec,exact,folded)
                if mode == 'validate' then
                    report(context,label,{'TargetPath','Status','Detail','ProposedIncludeOnExport'},rows,mode)
                elseif mode == 'preview' then
                    local counts, overlaps, union = {}, {}, {}
                    local progress = Progress { title=label .. ' — counting assignments', functionContext=context }
                    progress:setCancelable(true)
                    local photos = catalog:getAllPhotos()
                    local ids = {}
                    for path,k in pairs(exact) do ids[k.localIdentifier] = path end
                    for i,p in ipairs(photos) do
                        if progress:isCanceled() then return end
                        local seen = {}
                        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                            local path = ids[k.localIdentifier]
                            if path and not seen[path] then
                                counts[path]=(counts[path] or 0)+1
                                seen[path]=true
                            end
                        end
                        local targets = {}
                        for index,m in ipairs(spec.mappings) do
                            if seen[m[1]] and m[2] ~= '' then
                                if seen[m[2]] then overlaps[index]=(overlaps[index] or 0)+1 end
                                if safeMapping(m) and not seen[m[2]] then targets[m[2]]=true end
                            end
                        end
                        for dest in pairs(targets) do union[dest]=(union[dest] or 0)+1 end
                        if i % 50 == 0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
                    end
                    progress:done()
                    local status = {}
                    for _,r in ipairs(rows) do status[r[1]]=r[2] end
                    local result = {}
                    for index,m in ipairs(spec.mappings) do
                        result[#result+1]={m[1],m[2],m[3],exact[m[1]] and 'EXISTS' or 'ABSENT',
                            counts[m[1]] or 0, m[2]=='' and 'N/A' or (status[m[2]] or 'UNSPECIFIED'),
                            counts[m[2]] or 0, overlaps[index] or 0, union[m[2]] or 0, tostring(safeMapping(m))}
                    end
                    report(context,label,{'SourcePath','DestinationPath','ProposedAction','SourceStatus',
                        'SourceDirectCount','DestinationStatus','DestinationDirectCount','SourceDestinationOverlap','UniqueNewAssignmentsForDestination','EligibleForAdditiveMigration'},result,mode)
                elseif mode == 'create' then
                    if #missing == 0 then
                        Dialogs.message(label,'No unblocked missing paths. Run validation to inspect conflicts.','info')
                        return
                    end
                    -- Conflicts are deliberately not provisioned. No existing keyword is edited.
                    local publicCount = 0
                    for _,path in ipairs(missing) do
                        if exportable(path) then publicCount = publicCount + 1 end
                    end
                    local decision = Dialogs.confirm(label .. ' — create keywords?',
                        'Create ' .. #missing .. ' missing keyword paths (including containers).\n\n' ..
                        'Included on export: ' .. publicCount .. '\n' ..
                        'Not included on export: ' .. (#missing - publicCount) .. '\n\n' ..
                        'See Validate Keyword Architecture for the full list.\n' ..
                        'No existing keywords or photo assignments will be changed.\n' ..
                        'Use a backed-up test catalogue first.',
                        'Create','Cancel')
                    if decision ~= 'ok' then return end
                    local created = 0
                    local result = catalog:withWriteAccessDo('Create Shoot Agent keywords',function()
                        local live, lower = scan(catalog)
                        local _, now = plan(spec,live,lower)
                        assert(table.concat(now,'\n') == table.concat(missing,'\n'),
                            'Hierarchy changed since confirmation; run validation again')
                        for _, path in ipairs(now) do
                            local parent,name = split(path)
                            assert(not parent or live[parent], 'Missing parent: ' .. path)
                            local k = catalog:createKeyword(name,{},exportable(path),parent and live[parent] or nil,false)
                            assert(k,'Creation refused: ' .. path)
                            live[path]=k
                            created=created+1
                        end
                    end)
                    assert(result == 'executed' or result == nil,'Write gate did not execute: ' .. tostring(result))
                    local after = scan(catalog)
                    for _,path in ipairs(missing) do assert(after[path],'Post-write verification failed: ' .. path) end
                    Dialogs.message(label .. ' — creation complete',
                        'Verified ' .. created .. ' new keyword paths. No photograph assignments changed. Run validation again.','info')
                elseif mode == 'migrate' then
                    local eligible = {}
                    for _,m in ipairs(spec.mappings) do
                        if safeMapping(m) then
                            assert(exact[m[2]],'Missing destination: ' .. m[2])
                            assert(exact[m[2]]:getAttributes().keywordType ~= 'person','Protected destination')
                            if exact[m[1]] then
                                assert(exact[m[1]]:getAttributes().keywordType ~= 'person','Protected source')
                                eligible[#eligible+1]=m
                            end
                        end
                    end
                    local chosen = Dialogs.runOpenPanel { title='Choose local migration log destination',
                        canChooseFiles=false, canChooseDirectories=true, allowsMultipleSelection=false }
                    if not chosen then return end
                    local dir = Paths.child(chosen[1], 'ShootMigration-' .. os.date('%Y%m%d-%H%M%S'))
                    assert(not Files.exists(dir),'Log folder exists')
                    local photos = catalog:getAllPhotos()
                    local function collect(p, live)
                        local seen, additions = {}, {}
                        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do seen[k.localIdentifier]=true end
                        for _,m in ipairs(eligible) do
                            local src,dst=live[m[1]],live[m[2]]
                            assert(src and dst,'Hierarchy changed')
                            if seen[src.localIdentifier] and not seen[dst.localIdentifier] then
                                additions[m[2]]=dst
                            end
                        end
                        return additions
                    end
                    local total, affected = 0,0
                    for i,p in ipairs(photos) do
                        local n=0
                        for _ in pairs(collect(p,exact)) do n=n+1 end
                        if n>0 then affected=affected+1; total=total+n end
                        if i%50==0 then Tasks.yield() end
                    end
                    if total==0 then Dialogs.message(label,'No eligible assignments to add.','info'); return end
                    if Dialogs.confirm(label .. ' — additive migration?',
                        'Add ' .. total .. ' keyword assignments to ' .. affected ..
                        ' catalogue photographs. Original assignments retained. Ambiguous mappings excluded. Back up and test first.',
                        'Apply','Cancel') ~= 'ok' then return end
                    assert(Files.createAllDirectories(dir),'Cannot create log folder')
                    local log=assert(io.open(Paths.child(dir,'migration.csv'),'wb'))
                    context:addCleanupHandler(function() log:close() end)
                    row(log,{'PhotoLocalID','AddedKeywordPath','Status'})
                    local done=0
                    local result=catalog:withWriteAccessDo('Add migrated Shoot Agent keywords',function()
                        local live=scan(catalog)
                        for _,m in ipairs(eligible) do
                            assert(live[m[1]] and live[m[2]] and
                                live[m[1]].localIdentifier==exact[m[1]].localIdentifier and
                                live[m[2]].localIdentifier==exact[m[2]].localIdentifier,
                                'Hierarchy changed since preview')
                        end
                        -- Rebuild and verify the whole plan before any write.
                        local pending={}
                        for _,p in ipairs(photos) do
                            for path,k in pairs(collect(p,live)) do
                                pending[#pending+1]={photo=p,path=path,keyword=k}
                            end
                        end
                        assert(#pending==total,'Assignment count changed; rerun preview')
                        for _,item in ipairs(pending) do
                            row(log,{item.photo.localIdentifier,item.path,'ATTEMPT'})
                            assert(log:flush())
                            item.photo:addKeyword(item.keyword)
                            done=done+1
                        end
                    end)
                    assert(result=='executed' or result==nil,'Write gate did not execute')
                    assert(done==total,'Incomplete migration')
                    for _,p in ipairs(photos) do
                        assert(next(collect(p,exact))==nil,'Post-write verification failed')
                    end
                    assert(log:flush())
                    local marker=assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
                    assert(marker:write(label .. '\nVerified added assignments: ' .. done .. '\n'))
                    assert(marker:close())
                    Dialogs.message(label .. ' — migration complete',
                        'Verified ' .. done .. ' additions. Original keywords retained. Log: ' .. dir,'info')
                else error('Unknown architecture operation') end
            end)
        end)
        if not ok then Dialogs.message(label .. ' — ' .. mode .. ' failed',tostring(err),'critical') end
    end)
end
return M
