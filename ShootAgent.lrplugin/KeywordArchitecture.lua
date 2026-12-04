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
        rows[#rows+1] = {path,status,detail}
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
            label = string.format('Photo Shoot Agent %d.%d.%d',v.major,v.minor,v.revision)
            local spec = dofile(Paths.child(_PLUGIN.path,'KeywordSpec.lua'))
            Context.callWithContext('Keyword architecture',function(context)
                local catalog = App.activeCatalog()
                local exact,folded = scan(catalog)
                local rows,missing = plan(spec,exact,folded)
                if mode == 'validate' then
                    report(context,label,{'TargetPath','Status','Detail'},rows,mode)
                elseif mode == 'preview' then
                    local counts = {}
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
                        if i % 50 == 0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
                    end
                    progress:done()
                    local status = {}
                    for _,r in ipairs(rows) do status[r[1]]=r[2] end
                    local result = {}
                    for _,m in ipairs(spec.mappings) do
                        result[#result+1]={m[1],m[2],m[3],exact[m[1]] and 'EXISTS' or 'ABSENT',
                            counts[m[1]] or 0, m[2]=='' and 'N/A' or (status[m[2]] or 'UNSPECIFIED'),
                            counts[m[2]] or 0}
                    end
                    report(context,label,{'SourcePath','DestinationPath','ProposedAction','SourceStatus',
                        'SourceDirectCount','DestinationStatus','DestinationDirectCount'},result,mode)
                elseif mode == 'create' then
                    if #missing == 0 then
                        Dialogs.message(label,'No unblocked missing paths. Run validation to inspect conflicts.','info')
                        return
                    end
                    -- Conflicts are deliberately not provisioned. No existing keyword is edited.
                    local decision = Dialogs.confirm(label .. ' — create keywords?',
                        'Create ' .. #missing .. ' missing paths (including containers), with Include on Export disabled.\n\n' ..
                        table.concat(missing,'\n') ..
                        '\n\nNo assignments, moves, merges or deletions. Use a backed-up test catalogue first.',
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
                            local k = catalog:createKeyword(name,{},false,parent and live[parent] or nil,false)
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
                else error('Unknown architecture operation') end
            end)
        end)
        if not ok then Dialogs.message(label .. ' — ' .. mode .. ' failed',tostring(err),'critical') end
    end)
end
return M
