-- Run from repository root: lua tests/intent-collection-rules.lua
local spec=dofile('ShootAgent.lrplugin/IntentCollectionRules.lua')
local intent=dofile('ShootAgent.lrplugin/Intent.lua')
-- Test the controlled vocabulary and generated rule shape, not Lightroom's SDK matcher.
local function matches(rule,value)
    if rule.combine then
        local result=rule.combine=='intersect'
        for _,child in ipairs(rule) do
            if rule.combine=='intersect' then result=matches(child,value) and result
            else result=matches(child,value) or result end
        end
        return result
    end
    if rule.criteria=='fileFormat' then return rule.operation=='!=' and rule.value=='VIDEO' end
    assert(rule.criteria=='sdktext:com.nikkh.lr-photo-shoot-agent.photographicIntent')
    if rule.operation=='empty' then return value=='' end
    assert(rule.operation=='all')
    return value:lower():find(rule.value,1,true)~=nil
end
local expected={'Photographic Work','Personal Snapshots','Reference Photographs','Undetermined'}
for i,value in ipairs(intent.values) do
    local n=0
    for _,d in ipairs(spec.definitions) do
        if d[2] and matches(spec.rules(d[2]),value) then
            assert(d[1]==expected[i]); n=n+1
        end
    end
    assert(n==1,'Intent membership must be exclusive: '..value)
end
assert(matches(spec.rules('undetermined'),''))
for _,d in ipairs(spec.definitions) do
    local rules=spec.rules(d[2])
    assert(spec.same(rules,spec.rules(d[2])))
    assert(rules[1].criteria=='fileFormat' and rules[1].value=='VIDEO' and rules[1].operation=='!=')
    if d[2]~='undetermined' and d[2] then assert(not matches(rules,'')) end
end
assert(not spec.same(spec.rules('work'),spec.rules('reference')))
print('Intent collection rule tests passed')
