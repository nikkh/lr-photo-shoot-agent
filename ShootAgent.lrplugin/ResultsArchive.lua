-- macOS ZIP reader. Never extract archive-controlled paths onto disk.
local Tasks=import 'LrTasks'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local UUID=import 'LrUUID'
local M={}
local function quote(s) return "'"..s:gsub("'", "'\\''").."'" end
local function read(path,limit)
    local f=assert(io.open(path,'rb'))
    local s=f:read(limit+1) or ''
    f:close()
    assert(#s<=limit,'Results archive exceeds size limit')
    return s
end
function M.stage(dir,archive,context)
    local staging=Paths.child(dir,'results-stage-'..UUID.generateUUID())
    assert(not Files.exists(staging),'Results staging already exists')
    assert(Files.createAllDirectories(staging))
    context:addCleanupHandler(function() Files.delete(staging) end)
    local list=Paths.child(staging,'entries.txt')
    -- Bound archive size and command output. Shell file limit is in 512-byte
    -- blocks on macOS bash/sh; explicit byte checks below are authoritative.
    local f=assert(io.open(archive,'rb'))
    local size=f:seek('end'); f:close()
    assert(size and size>0 and size<=16*1024*1024,'Results ZIP exceeds 16 MiB limit or is empty')
    local snapshot=Paths.child(staging,'input.zip')
    assert(Files.copy(archive,snapshot),'Cannot copy results ZIP to staging')
    local prefix='ulimit -f 32768; '
    assert(Tasks.execute(prefix..'/usr/bin/unzip -Z -1 '..quote(snapshot)..' > '..quote(list))==0,'Cannot list results ZIP')
    local names=read(list,4096)
    local seen={}
    for name in names:gmatch('[^\n]+') do
        assert(name=='results.csv' or name=='result-keywords.csv' or name=='result-removals.csv' or name=='result-assessments.csv' or name=='result-text-corrections.csv' or name=='result-review-issues.csv' or name=='result-review-resolutions.csv' or name=='result-auto-attributes.csv' or name=='result-dynamic-keywords.csv' or name=='result-intent.csv' or name=='result-locations.csv' or name=='result-colours.csv','Unexpected ZIP entry: '..name)
        assert(not seen[name],'Duplicate ZIP entry: '..name)
        seen[name]=true
    end
    assert(seen['results.csv'] and seen['result-keywords.csv'],'Results ZIP must contain both CSV files at its root')
    local entries={'results.csv','result-keywords.csv'}
    if seen['result-removals.csv'] then entries[#entries+1]='result-removals.csv' end
    if seen['result-assessments.csv'] then entries[#entries+1]='result-assessments.csv' end
    if seen['result-text-corrections.csv'] then entries[#entries+1]='result-text-corrections.csv' end
    if seen['result-review-issues.csv'] then entries[#entries+1]='result-review-issues.csv' end
    if seen['result-review-resolutions.csv'] then entries[#entries+1]='result-review-resolutions.csv' end
    if seen['result-auto-attributes.csv'] then entries[#entries+1]='result-auto-attributes.csv' end
    if seen['result-dynamic-keywords.csv'] then entries[#entries+1]='result-dynamic-keywords.csv' end
    if seen['result-intent.csv'] then entries[#entries+1]='result-intent.csv' end
    if seen['result-locations.csv'] then entries[#entries+1]='result-locations.csv' end
    if seen['result-colours.csv'] then entries[#entries+1]='result-colours.csv' end
    for _,name in ipairs(entries) do
        local dest=Paths.child(staging,name)
        -- stdout redirection creates regular files with our chosen names even
        -- if a malicious archive marks its entries as symlinks.
        assert(Tasks.execute(prefix..'/usr/bin/unzip -p '..quote(snapshot)..' '..quote(name)..' > '..quote(dest))==0,'Cannot read ZIP entry: '..name)
        read(dest,16*1024*1024)
    end
    return staging
end
return M
