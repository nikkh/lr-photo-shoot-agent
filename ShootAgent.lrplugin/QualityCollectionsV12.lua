local M={}
local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function r(c,o,v) return {criteria=c,operation=o,value=v} end
local function f(n,o,v) return r(prefix..n,o,v) end
local function g(mode,...) local t={...}; t.combine=mode; return t end
local function ready(...) return g('intersect',r('pick','==',1),r('labelColor','==',3),r('fileFormat','!=','VIDEO'),...) end
local function unknown() return g('union',f('photographicIntent','empty',''),f('photographicIntent','all','undetermined')) end
local function flag(t) return f('qualityParentFlags','all',t) end
M.health={
 {'Unresolved Photographic Intent',ready(unknown())},
 {'Wildlife Identification Opportunities',ready(f('photographicIntent','noneOf','personal'),g('union',flag('identifybird'),flag('identifymammal'),flag('identifyinsect')))},
 {'Botanical Identification Opportunities',ready(f('photographicIntent','noneOf','personal'),g('union',flag('identifyplant'),flag('identifyfungus')))},
 {'Organisational Parent Assignments',ready(flag('organisationparent'))},
 {'Potentially Redundant Parent Assignments',ready(flag('redundantparent'))},
 {'Missing Genre',ready(f('photographicIntent','all','work'),r('keywords','noneOf','GENRE'))},
 {'Missing Subject',ready(r('keywords','noneOf','~WHAT'))},
 {'Missing Location',ready(r('keywords','noneOf','~WHERE'))}
}
local promotions={combine='union'}
for a=2,5 do for n=0,a-2 do
    promotions[#promotions+1]=g('intersect',f('aiRating','all',tostring(a)),r('rating','==',n))
end end
M.ratings={
 {'Significant Potential Promotion',ready(f('photographicIntent','all','work'),promotions)},
 {'Photographic Work Not Assessed',ready(f('photographicIntent','all','work'),f('aiRating','empty',''))}
}
M.healthKeep={'Awaiting AI Enrichment','Without Keywords','Missing GPS'}
M.ratingKeep={'1 star','2 stars','3 stars','4 stars','5 stars','Four stars and above'}
-- Standard pre-1.1 completeness rules, used only as migration fingerprints.
M.oldHealth={
 {'Missing Genre',g('intersect',r('keywords','noneOf','GENRE'))},
 {'Missing Subject',g('intersect',r('keywords','noneOf','~WHAT'))},
 {'Missing Location',g('intersect',r('keywords','noneOf','~WHERE'))}
}
M.oldRatings={{'Not assessed',g('intersect',f('aiRating','empty',''),r('fileFormat','!=','VIDEO'),r('pick','!=',-1))}}
return M
