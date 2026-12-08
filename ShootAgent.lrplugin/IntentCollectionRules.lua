-- Controlled vocabulary: match one discriminating token, not shared words.
local M={}
local criteria='sdktext:com.nikkh.lr-photo-shoot-agent.photographicIntent'
M.definitions={
    {'Photographic Work','work'},
    {'Personal Snapshots','personal'},
    {'Reference Photographs','reference'},
    {'Undetermined','undetermined'},
    {'All Photographs',false}
}
function M.rules(token)
    local rules={combine='intersect',{criteria='fileFormat',operation='!=',value='VIDEO'}}
    if token=='undetermined' then
        rules[#rules+1]={combine='union',{criteria=criteria,operation='empty',value=''},{criteria=criteria,operation='all',value=token}}
    elseif token then
        rules[#rules+1]={criteria=criteria,operation='all',value=token}
    end
    return rules
end
function M.same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not M.same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
return M
