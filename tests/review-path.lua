local resolver=dofile('ShootAgent.lrplugin/ReviewPath.lua')
local policy=dofile('ShootAgent.lrplugin/EnrichmentPolicy.lua')
local idx={}
local function add(path,aliases) idx[path]={getSynonyms=function() return aliases or {} end} end
local bird='~WHAT|~Living Things|~Animals|bird'
add(bird)
add(bird..'|Cormorant')
add('~WHAT|~Objects|~Domestic Objects|clock')
add('~WHERE|United Kingdom|England|Cornwall|Bolventor')
add('~WHERE|United States|California|Bolventor')
local function yes() return true end
local function check(old,expected,allowNew,eligible)
    local actual=resolver.resolve(old,idx,policy.assignable,eligible or yes,allowNew)
    assert(actual==expected,old..' expected '..expected..' got '..actual)
end
check('~WHAT|~Animals|Birds|Cormorant',bird..'|Cormorant',true)
check('~WHAT|~Animals|Birds|Shag',bird..'|Shag',true)
check('~WHAT|~Object|clock','~WHAT|~Objects|~Domestic Objects|clock',true)
check('~WHERE|England|Cornwall|Bolventor','~WHERE|United Kingdom|England|Cornwall|Bolventor',true)
check('~WHERE|England|Cornwall|Bolventor','',false,function() return false end)
check('~WHAT|~Concept|dark','',true)
check('~WHAT|~Animals|~Pets|Cormorant','',true)
check('~WHAT|~Structures & Architecture|former pub','',true)
add('~WHAT|~Objects|~Equipment & Tools|clock')
check('~WHAT|~Object|clock','',true)
print('Historical review path regression passed')
