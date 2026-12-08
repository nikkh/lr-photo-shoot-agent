-- Run from repository root: lua tests/production-keywords.lua
local p=dofile('ShootAgent.lrplugin/EnrichmentPolicy.lua')
local cases={
    {'~WHAT|~Living Things|~Animals|bird|Kestrel',true},
    {'~WHAT|~Living Things|~Plants|herbaceous plant|Cow Parsley',true},
    {'~WHAT|~Built Environment|~Commercial Premises|pub',true},
    {'~WHAT|~Objects|~Domestic Objects|clock',true},
    {'~WHAT|Concept|dark',false},
    {'~WHAT|~Concept|dark',false},
    {'~WHAT|~Animals|bird|Kestrel',false},
    {'~WHAT|~Built Environment|~Commercial Premises|former pub',false},
    {'~WHAT|~Built Environment|~Other Structures|boarded-up building',false},
    {'~WHAT|~Built Environment|~Other Structures|repurposed building',false},
    {'~ATTRIBUTE|~Characteristic|former use',true},
    {'~ATTRIBUTE|~Characteristic|repurposed',true},
    {'~WHERE|United Kingdom|England|Staffordshire|Lichfield',true},
    {'~WHERE|England|Staffordshire|Lichfield',false},
    {'~WHERE|USA|California',false},
    {'~WHERE|United States|California',true},
    {'~CONTEXT|~Occasion|Wedding',true},
    {'~PHOTOGRAPHY|~Purpose|Personal record',false},
    {'~PHOTOGRAPHY|~Project|Meanwhile',false},
}
for _,c in ipairs(cases) do assert(p.assignable(c[1])==c[2],c[1]) end
assert(p.version=='enrichment-1','Do not reset existing enrichment queue')
print('Production keyword policy regression passed: '..#cases..' cases')
