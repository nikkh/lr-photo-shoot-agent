-- Run from repository root: lua tests/review-order.lua
local order=dofile('ShootAgent.lrplugin/ReviewOrder.lua')
local issues=dofile('ShootAgent.lrplugin/ReviewIssues.lua')
local function record(key,batch,proposed,incorrect,status)
    local r=issues.legacy(key,'Species identification','Test',proposed,batch)
    r.incorrect=incorrect; r.status=status or 'Open'; return r
end
local records={
    record('old-blank','old','',''),
    record('old-replacement','old','A','B'),
    record('old-addition','old','C',''),
    record('new-addition','current','D',''),
    record('new-replacement','current','E','F'),
    record('new-blank','current','',''),
    record('declined','current','G','H','Declined'),
    record('newest-replacement','current','I','J'),
}
local before=issues.pack(records)
local expected={'newest-replacement','new-replacement','old-replacement','new-addition','old-addition','new-blank','old-blank'}
local result=order.open(records,'current')
assert(#result==#expected)
for i,key in ipairs(expected) do assert(result[i].key==key); assert(result[i].status=='Open') end
assert(issues.pack(records)==before,'Ordering mutated ledger')
assert(result[1]==records[8],'Must retain original record identity for decisions')
assert(#order.open({},'')==0)
print('Review order tests passed')
