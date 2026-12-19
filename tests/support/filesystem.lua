-- Filesystem operations for the command tests, which run on macOS or Linux.
local M={}

local function run(command,path)
    local quoted="'"..path:gsub("'","'\\''").."'"
    local result=os.execute(command..' '..quoted)
    -- Lua 5.1 returns a numeric status. Newer Lua versions return true on success.
    return result==0 or result==true
end

function M.mkdir(path)
    return run('mkdir',path)
end

function M.rmdir(path)
    return run('rmdir',path)
end

function M.exists(path)
    if run('test -d',path) then return 'directory' end
    local file=io.open(path,'rb')
    if file then
        file:close()
        return 'file'
    end
end

return M
