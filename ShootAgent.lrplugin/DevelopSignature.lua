local M={}
local Tasks=import 'LrTasks'
local MD5=import 'LrMD5'
local function serialize(v,active)
    local t=type(v)
    if t=='string' then return 's'..#v..':'..v end
    if t=='number' then return 'n'..string.format('%.17g',v)..';' end
    if t=='boolean' then return v and 'b1' or 'b0' end
    assert(t=='table','Unsupported Develop setting type: '..t)
    assert(not active[v],'Cyclic Develop settings')
    active[v]=true
    local entries={}
    for k,x in pairs(v) do
        assert(type(k)=='string' or type(k)=='number','Unsupported Develop setting key')
        entries[#entries+1]=serialize(k,active)..serialize(x,active)
    end
    table.sort(entries)
    active[v]=nil
    return 't'..#entries..':'..table.concat(entries)
end
function M.read(p)
    local ok,value=Tasks.pcall(function()
        local settings=p:getDevelopSettings()
        assert(type(settings)=='table' and next(settings),'Develop settings unavailable')
        local digest=MD5.digest(serialize(settings,{})..serialize(p:getRawMetadata('orientation') or '',{}))
        assert(type(digest)=='string' and #digest>0,'Missing digest')
        return 'v1:'..(digest:gsub('.',function(c) return string.format('%02x',c:byte()) end))
    end)
    return ok and value or ''
end
function M.status(p)
    local saved=p:getPropertyForPlugin(_PLUGIN,'aiDevelopSignature') or ''
    if (p:getPropertyForPlugin(_PLUGIN,'aiAssessmentBatch') or '')=='' then return 'Not assessed' end
    if saved=='' then return 'Unverified' end
    local now=M.read(p)
    if now=='' then return 'Unverified' end
    return now==saved and 'Current' or 'Outdated'
end
return M
