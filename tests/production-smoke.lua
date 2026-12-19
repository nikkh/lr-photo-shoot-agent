local base='ShootAgent.lrplugin/'
local intent=dofile(base..'Intent.lua')
local dynamic=dofile(base..'DynamicKeywords.lua')
local location=dofile(base..'Location.lua')
local geo=dofile(base..'GeoLookup.lua')
local policy=dofile(base..'EnrichmentPolicy.lua')
local old={photographicIntent='Personal snapshot',photographicIntentSource='Manual',aiIntent='',aiIntentEvidence='',intentOverride='Personal snapshot'}
local result=intent.propose(old,{Intent='Photographic work',Confidence='High',Evidence='Composition'})
assert(result.photographicIntent=='Personal snapshot' and result.aiIntent=='Photographic work')
result.intentOverride=''
assert(intent.effective(result).photographicIntent=='Photographic work')
assert(intent.propose(result,{Intent='Photographic work',Confidence='Uncertain',Evidence='Ambiguous'}).photographicIntent=='Undetermined')
local function keyword(name)
    return {getName=function() return name end,getSynonyms=function() return {} end}
end
local exact={['~WHAT']=keyword('~WHAT'),['~WHAT|~Living Things']=keyword('~Living Things'),['~WHAT|~Living Things|~Animals']=keyword('~Animals')}
local exported={['~WHAT']=true,['~WHAT|~Living Things']=true,['~WHAT|~Living Things|~Animals']=true}
assert(dynamic.decide('~WHAT|~Living Things|~Animals|mammal|Zebra','High',exact,exported,policy)=='~WHAT|~Living Things|~Animals|mammal|Zebra')
assert(not dynamic.decide('~WHAT|~Living Things|~Animals|mammal|Zebra','Uncertain',exact,exported,policy))
assert(not dynamic.parts('~PHOTOGRAPHY|~Project|Meanwhile'))
assert(not dynamic.parts('~WHAT|~WHO|name'))
assert(not dynamic.parts('~WHAT|animal||zebra'))
local native={country='',state='',city='',location=''}
local r={Confidence='High',Evidence='Verified capture location',Source='GPS',KeywordPath='~WHERE|United Kingdom|England',Country='United Kingdom',State='England',City='',Sublocation=''}
local o={Latitude='52',Longitude='-1'}
local loc,p=location.propose(native,r,o,{}, {['~WHERE']=keyword('~WHERE')},{['~WHERE']=true},{})
assert(p==r.KeywordPath and loc.country=='United Kingdom')
native.country='France'
loc,p=location.propose(native,r,o,{}, {['~WHERE']=keyword('~WHERE')},{['~WHERE']=true},{})
assert(not p and loc.country=='France')
local temp=os.tmpname()
local f=assert(io.open(temp,'w'))
f:write(table.concat({'1','Test town','Test town','','52','-1','P','PPL','GB','','ENG','00','','','1','','','','2026-01-01'},'\t')..'\n')
local function place(id,name,latitude,longitude,kind,feature)
    f:write(table.concat({id,name,name,'',latitude,longitude,kind,feature,'GB','','ENG','00','','',
        '1','','','','2026-01-01'},'\t')..'\n')
end
place('2','Excluded subdivision',52.24,-3,'P','PPLX')
place('3','Excluded building',52.24,-3,'S','BLDG')
place('4','Across bucket boundary',52.45,-3,'P','PPL')
place('5','Across dateline',52,-179.99,'P','PPL')
place('6','Too far north',20.23,20,'P','PPL')
place('7','Tie keeps first row',52.45,-3,'P','PPL')
f:close()
local points={{latitude=52,longitude=-1},{latitude=52,longitude=-1},{latitude=20,longitude=20},
    {latitude=52.24,longitude=-3},{latitude=52,longitude=179.99}}
local found=geo.lookup(temp,points)
assert(points[1].lookupKey==points[2].lookupKey)
assert(found[points[1].lookupKey].best.name=='Test town')
assert(not found[points[3].lookupKey].best)
assert(found[points[4].lookupKey].best.id=='4')
assert(found[points[5].lookupKey].best.name=='Across dateline')
os.remove(temp)
assert(geo.lookup(temp,points,nil,found)[points[1].lookupKey].best.name=='Test town')
print('Production policy smoke tests passed')
