local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Dialogs=import 'LrDialogs'
local function run(ctx)
    local w=dofile(Paths.child(_PLUGIN.path,'Workload.lua'))
    local dest=Dialogs.runOpenPanel{title='Save GPS evidence and review metadata in a private folder',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
    if not dest then return end
    local progress=import('LrProgressScope'){title='Export GPS and review workload',functionContext=ctx}
    progress:setCancelable(true)
    local function check()
        if progress:isCanceled() then error('Export cancelled') end
        Tasks.yield()
    end
    local gps,review,n,m=w.scan(import('LrApplication').activeCatalog(),function(i,total)
        progress:setCaption('Reading catalogue record '..i..' of '..total)
        progress:setPortionComplete(i-1,total+1)
        check()
    end)
    check()
    local id='Workload-'..os.date('%Y%m%d-%H%M%S')..'-'..import('LrUUID').generateUUID():sub(1,8)
    local final=Paths.child(dest[1],id)
    local temp=final..'.partial'
    assert(not Files.exists(temp) and not Files.exists(final),'Output folder already exists')
    assert(Files.createAllDirectories(temp))
    local file
    ctx:addCleanupHandler(function()
        if file then file:close() end
        if Files.exists(temp) then Files.delete(temp) end
    end)
    local function save(name,header,rows)
        progress:setCaption('Writing '..name)
        file=assert(io.open(Paths.child(temp,name),'wb'))
        assert(file:write(w.csv(header,#header)))
        for i,row in ipairs(rows) do
            if i%100==0 then check() end
            assert(file:write(w.csv(row,#header)))
        end
        assert(file:close());file=nil
    end
    save('GPS-'..id..'.csv',w.gps,gps)
    save('Review-'..id..'.csv',w.review,review)
    check()
    assert(Files.move(temp,final),'Cannot publish export folder')
    progress:done()
    Dialogs.message('Workload exported',n..' missing GPS across '..#gps..' groups. '..m..' active review photos. '..#review..' total issue or summary rows including exceptions. No catalogue changes.\n'..final,'info')
    import('LrShell').revealInShell(Paths.child(final,'GPS-'..id..'.csv'))
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() import('LrFunctionContext').callWithContext('Export workload',run) end)
    if not ok then Dialogs.message('Workload export',tostring(err),'warning') end
end)
