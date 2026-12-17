local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Dialogs=import 'LrDialogs'
local function run(ctx)
    local w=dofile(Paths.child(_PLUGIN.path,'Workload.lua'))
    local evidence=dofile(Paths.child(_PLUGIN.path,'GeographicEvidence.lua'))
    local dest=Dialogs.runOpenPanel{title='Save private geographic evidence CSV',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
    if not dest then return end
    local progress=import('LrProgressScope'){title='Export geographic evidence',functionContext=ctx}
    progress:setCancelable(true)
    local function check()
        if progress:isCanceled() then error('Export cancelled') end
        Tasks.yield()
    end
    local rows,n,m=evidence.scan(import('LrApplication').activeCatalog(),function(i,total)
        progress:setCaption('Reading catalogue record '..i..' of '..total)
        progress:setPortionComplete(i-1,total+1)
        check()
    end)
    check()
    local final=Paths.child(dest[1],'GeographicEvidence-'..os.date('%Y%m%d-%H%M%S')..'-'..import('LrUUID').generateUUID():sub(1,8)..'.csv')
    local temp=final..'.partial'
    assert(not Files.exists(temp) and not Files.exists(final),'Output already exists')
    local file=assert(io.open(temp,'wb'))
    ctx:addCleanupHandler(function()
        if file then file:close() end
        if Files.exists(temp) then Files.delete(temp) end
    end)
    progress:setCaption('Writing geographic evidence')
    assert(file:write(w.csv(evidence.header,#evidence.header)))
    for i,row in ipairs(rows) do
        if i%100==0 then check() end
        assert(file:write(w.csv(row,#evidence.header)))
    end
    check()
    assert(file:close());file=nil
    assert(Files.move(temp,final),'Cannot publish evidence export')
    progress:done()
    Dialogs.message('Geographic evidence saved',#rows..' stills. '..n..' picked green stills without valid GPS. '..m..' records with shared cross-location or conflicting coordinates. No catalogue changes.','info')
    import('LrShell').revealInShell(final)
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() import('LrFunctionContext').callWithContext('Geographic evidence',run) end)
    if not ok then Dialogs.message('Evidence export',tostring(err),'warning') end
end)
