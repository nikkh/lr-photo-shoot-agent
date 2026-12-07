local M={}
local spec=dofile(import('LrPathUtils').child(_PLUGIN.path,'KeywordSpec.lua'))
local retired={}
for _,m in ipairs(spec.mappings) do
    if m[1]:match('^~PHOTOGRAPHY|~Genre|') then retired[m[1]:lower()]=true end
end
function M.allowed(path)
    if not path:match('^~PHOTOGRAPHY|~Genre|[^|]+') then return false end
    if path:find('[\r\n%z]') or path:find('||',1,true) or path:sub(-1)=='|' then return false end
    for part in path:sub(#'~PHOTOGRAPHY|~Genre|'+1):gmatch('[^|]+') do
        if part:sub(1,1)=='~' or not part:match('%S') then return false end
    end
    local lower=path:lower()
    for old in pairs(retired) do
        if lower==old or lower:sub(1,#old+1)==old..'|' then return false end
    end
    return true
end
return M
