local M={}
M.fields={'classifiedBatch','batchHistory','reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}
function M.read(p)
    local t={}
    for _,k in ipairs(M.fields) do t[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
    return t
end
function M.history(state)
    local set={}
    for id in state.batchHistory:gmatch('[^\r\n]+') do set[id]=true end
    if state.classifiedBatch~='' then set[state.classifiedBatch]=true end
    return set
end
function M.contains(p,batch)
    return M.history(M.read(p))[batch]==true
end
function M.append(state,batch)
    local set=M.history(state)
    set[batch]=true
    local ids={}
    for id in pairs(set) do ids[#ids+1]=id end
    table.sort(ids)
    return table.concat(ids,'\n')
end
function M.same(a,b)
    for _,k in ipairs(M.fields) do if a[k]~=b[k] then return false end end
    return true
end
return M
