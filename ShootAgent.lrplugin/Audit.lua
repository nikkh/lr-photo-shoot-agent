local Tasks = import 'LrTasks'
local App = import 'LrApplication'
local Dialogs = import 'LrDialogs'
local Files = import 'LrFileUtils'
local Paths = import 'LrPathUtils'
local Progress = import 'LrProgressScope'
local Context = import 'LrFunctionContext'

local info = dofile(Paths.child(_PLUGIN.path, 'Info.lua'))
local v = info.VERSION
local version = string.format('%d.%d.%d.%d', v.major, v.minor, v.revision, v.build)
local label = 'Photo Shoot Agent ' .. version

local function row(file, values)
    local out = {}
    for i = 1, #values do
        out[i] = '"' .. tostring(values[i]):gsub('"', '""') .. '"'
    end
    assert(file:write(table.concat(out, ',') .. '\r\n'))
end
local function present(v)
    return v ~= nil and tostring(v):match('%S') ~= nil
end
local allowed = { ['~WHAT']=true, ['~ATTRIBUTE']=true, ['~PHOTOGRAPHY']=true, ['~REVIEW']=true, ['~CONTEXT']=true }
local blocked = { ['~WHO']=true, ['~WHERE']=true, ['~Pets']=true,
    ['~Occasion']=true, ['~Relationship']=true }
Tasks.startAsyncTask(function()
    local ok, err = Tasks.pcall(function()
    Context.callWithContext('Shoot Agent audit', function(context)
        local chosen = Dialogs.runOpenPanel { title='Choose audit destination',
            canChooseFiles=false, canChooseDirectories=true, allowsMultipleSelection=false }
        if not chosen then return end
        local dir = Paths.child(chosen[1], 'ShootAudit-' .. os.date('%Y%m%d-%H%M%S'))
        assert(not Files.exists(dir), 'Audit folder already exists')
        assert(Files.createAllDirectories(dir), 'Cannot create audit folder')
        local progress = Progress { title='Export Metadata Audit', functionContext=context }
        progress:setCancelable(true)
        local function check()
            if progress:isCanceled() then error('Audit cancelled; output incomplete') end
        end
        local function open(name)
            local f = assert(io.open(Paths.child(dir,name),'wb'))
            context:addCleanupHandler(function() f:close() end)
            return f
        end
        local catalog = App.activeCatalog()
        local entries, byId = {}, {}
        local function walk(k, parent)
            check()
            local name = k:getName()
            if (blocked[name] and not (parent and parent.path == '~CONTEXT' and name == '~Occasion')) or k:getAttributes().keywordType == 'person' then return end
            if not parent and not allowed[name] then return end
            local e = { path=parent and (parent.path .. '|' .. name) or name,
                parent=parent, direct=0, inclusive=0 }
            entries[#entries+1] = e
            byId[k.localIdentifier] = e
            for _, child in ipairs(k:getChildren()) do walk(child,e) end
        end
        for _, k in ipairs(catalog:getKeywords()) do walk(k,nil) end
        local assignments = open('assignments.csv')
        local coverage = open('coverage.csv')
        row(assignments, {'PhotoID','KeywordPath'})
        row(coverage, {'PhotoID','Rating','CaptureYear','CameraModel','FileType','HasGPS','HasTitle','HasCaption','IsVirtualCopy'})
        local photos = catalog:getAllPhotos()
        local errors = open('metadata-errors.csv')
        row(errors, {'Accessor','Field','AffectedPhotos','FirstError'})
        local failures = {}
        local function read(p, accessor, field)
            local id = accessor .. ':' .. field
            local ok, value = Tasks.pcall(function() return p[accessor](p,field) end)
            if ok then return value,true end
            local failure = failures[id]
            if not failure then
                failure = {accessor,field,0,label .. ': ' .. tostring(value)}
                failures[id] = failure
            end
            failure[3] = failure[3] + 1
            return nil,false
        end
        local function value(p, accessor, field)
            local v,ok = read(p,accessor,field)
            if not ok or v == nil then return '' end
            return v
        end
        local function flag(p, accessor, field, predicate)
            local v,ok = read(p,accessor,field)
            if not ok then return '' end
            return predicate(v)
        end
        for i, p in ipairs(photos) do
            check()
            local direct, inclusive = {}, {}
            for _, k in ipairs(p:getRawMetadata('keywords') or {}) do
                local e = byId[k.localIdentifier]
                if e and not direct[e] then
                    direct[e] = true
                    e.direct = e.direct + 1
                    row(assignments,{i,e.path})
                    while e do
                        if not inclusive[e] then
                            inclusive[e]=true
                            e.inclusive=e.inclusive+1
                        end
                        e=e.parent
                    end
                end
            end
            local date = value(p,'getRawMetadata','dateTimeOriginalISO8601')
            local year = type(date)=='string' and (date:match('^%d%d%d%d') or '') or ''
            row(coverage,{i,value(p,'getRawMetadata','rating'),year,
                value(p,'getFormattedMetadata','cameraModel'),value(p,'getRawMetadata','fileFormat'),
                flag(p,'getRawMetadata','gps',function(v) return v ~= nil end),
                flag(p,'getFormattedMetadata','title',present),
                flag(p,'getFormattedMetadata','caption',present),
                flag(p,'getRawMetadata','isVirtualCopy',function(v) return v == true end)})
            if i % 50 == 0 then
                progress:setPortionComplete(i,#photos)
                Tasks.yield()
            end
        end
        check()
        local counts = open('keyword-counts.csv')
        row(counts,{'KeywordPath','DirectPhotoCount','InclusivePhotoCount'})
        table.sort(entries,function(a,b) return a.path < b.path end)
        for _, e in ipairs(entries) do row(counts,{e.path,e.direct,e.inclusive}) end
        local errorCount = 0
        for _, failure in pairs(failures) do row(errors,failure); errorCount=errorCount+1 end
        assert(errors:flush())
        assert(assignments:flush()); assert(coverage:flush()); assert(counts:flush())
        local done = assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
        assert(done:write('Version: '..version..'\nPhotos: '..#photos..'\nKeywords: '..#entries..'\nMetadata fields with errors: '..errorCount..'\n'))
        assert(done:close())
        progress:done()
        Dialogs.message(label .. ' — audit complete',dir .. '\nMetadata fields with errors: ' .. errorCount,'info')
    end)
    end)
    if not ok then
        Dialogs.message(label .. ' — audit failed', tostring(err), 'critical')
    end
end)
