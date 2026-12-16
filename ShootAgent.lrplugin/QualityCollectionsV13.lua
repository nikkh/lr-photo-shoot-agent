local M={}
local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function r(c,o,v) return {criteria=c,operation=o,value=v} end
local function f(n,o,v) return r(prefix..n,o,v) end
local function g(mode,...) local t={...}; t.combine=mode; return t end
local function ready(...) return g('intersect',r('pick','==',1),r('labelColor','==',3),r('fileFormat','!=','VIDEO'),...) end
function M.build(old)
    local health,ratings={},{}
    for _,d in ipairs(old.health) do
        if d[1]=='Wildlife Identification Opportunities' or d[1]=='Botanical Identification Opportunities' then
            local rule={combine='intersect'}
            for i,v in ipairs(d[2]) do rule[i]=v end
            rule[#rule+1]=f('photographicIntent','all','work')
            health[#health+1]={d[1],rule}
        else health[#health+1]=d end
    end
    health[#health+1]={'Missing GPS - Resolvable',ready(f('gpsStatus','all','resolvable'),f('gpsStatus','noneOf','unresolved'))}
    health[#health+1]={'Missing GPS - Unresolved',ready(f('gpsStatus','all','unresolved'))}
    health[#health+1]={'Approximate GPS',ready(f('gpsStatus','all','approximate'))}
    health[#health+1]={'Geographic Conflicts',ready(f('geoQuality','all','conflict'))}
    for _,d in ipairs(old.ratings) do
        if d[1]=='Significant Potential Promotion' then
            local rule={combine='intersect'}
            for i,v in ipairs(d[2]) do rule[i]=v end
            rule[#rule+1]=f('opportunityStatus','noneOf','acknowledged')
            ratings[#ratings+1]={d[1],rule}
        else ratings[#ratings+1]=d end
    end
    return {health=health,ratings=ratings}
end
return M
