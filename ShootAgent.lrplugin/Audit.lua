local Tasks = import 'LrTasks'
local App = import 'LrApplication'
local Dialogs = import 'LrDialogs'
local Files = import 'LrFileUtils'
local Paths = import 'LrPathUtils'
local Progress = import 'LrProgressScope'
local Context = import 'LrFunctionContext'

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
local allowed = { ['~WHAT']=true, ['~ATTRIBUTE']=true, ['~PHOTOGRAPHY']=true, ['~REVIEW']=true }
local blocked = { ['~WHO']=true, ['~WHERE']=true, ['~Pets']=true,
    ['~Occasion']=true, ['~Relationship']=true }
Tasks.startAsyncTask(function()
    Context.callWithContext('Shoot Agent audit', function(context)
        Dialogs.attachErrorDialogToFunctionContext(context)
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
            if blocked[name] or k:getAttributes().keywordType == 'person' then return end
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
            local date = p:getRawMetadata('dateTimeOriginalISO8601')
            local year = type(date)=='string' and (date:match('^%d%d%d%d') or '') or ''
            row(coverage,{i,p:getRawMetadata('rating') or 0,year,
                p:getFormattedMetadata('cameraModel') or '',p:getRawMetadata('fileFormat') or '',
                p:getRawMetadata('gps') ~= nil,present(p:getFormattedMetadata('title')),
                present(p:getFormattedMetadata('caption')),p:getRawMetadata('isVirtualCopy') == true})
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
        assert(assignments:flush()); assert(coverage:flush()); assert(counts:flush())
        local done = assert(io.open(Paths.child(dir,'COMPLETE.txt'),'wb'))
        assert(done:write('Photos: '..#photos..'\nKeywords: '..#entries..'\n'))
        assert(done:close())
        progress:done()
        Dialogs.message('Metadata audit complete',dir,'info')
    end)
end)
