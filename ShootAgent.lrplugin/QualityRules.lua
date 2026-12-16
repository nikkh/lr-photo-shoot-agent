local M={}
local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function r(c,o,v) return {criteria=c,operation=o,value=v} end
local function group(mode,...)
    local t={...}; t.combine=mode; return t
end
local function still(...) return group('intersect',r('fileFormat','!=','VIDEO'),...) end
local function f(name,op,value) return r(prefix..name,op,value) end
local function flag(token) return still(f('qualityParentFlags','all',token)) end
local function unknown()
    return group('union',f('photographicIntent','empty',''),f('photographicIntent','all','undetermined'))
end
local function likely()
    local g={combine='union'}
    for _,name in ipairs({'wildlife photography','abstract photography','astrophotography','architectural photography','landscape photography','still life photography','documentary photography'}) do
        g[#g+1]=r('keywords','all',name)
    end
    return g
end
M.health={
 {'Subject Quality - Not Audited',still(f('qualityParentFlags','empty',''))},
 {'Direct Parent Assignments',flag('directparent')},
 {'Unresolved Parent Assignments',flag('unresolvedparent')},
 {'Potentially Redundant Parent Assignments',flag('redundantparent')},
 {'Organisational Parent Assignments',flag('organisationparent')},
 {'Unidentified Birds',flag('identifybird')},
 {'Unidentified Mammals',flag('identifymammal')},
 {'Unidentified Insects',flag('identifyinsect')},
 {'Unidentified Plants',flag('identifyplant')},
 {'Unidentified Fungi',flag('identifyfungus')},
 {'Other Unresolved Subjects',flag('identifyother')},
 {'Intent - Not Assessed',still(f('aiIntent','empty',''))},
 {'Intent - Uncertain',still(unknown(),f('aiIntent','all','undetermined'))},
 {'Intent - Likely Photographic Work',still(unknown(),likely())},
 {'Intent - Remaining Undetermined',still(unknown(),{combine='intersect',unpack((function()
     local out={}; for _,x in ipairs(likely()) do out[#out+1]=r('keywords','noneOf',x.value) end; return out
 end)())})}
}
M.ratings={}
for _,entry in ipairs({
 {'Rating Agreement',function(a,n) return a==n end},
 {'Rating Discrepancy',function(a,n) return a~=n end},
 {'Potential Promotion',function(a,n) return a>n end},
 {'Potential Demotion',function(a,n) return a<n end},
 {'Significant Rating Discrepancy',function(a,n) return math.abs(a-n)>=2 end}
}) do
    local union={combine='union'}
    for a=1,5 do
        for n=0,5 do
            if entry[2](a,n) then union[#union+1]=group('intersect',f('aiRating','all',tostring(a)),r('rating','==',n)) end
        end
    end
    M.ratings[#M.ratings+1]={entry[1],still(union)}
end
return M
