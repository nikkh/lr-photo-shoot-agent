local p=dofile('ShootAgent.lrplugin/GeoQualityPolicy.lua')
local path='~WHERE|England|West Midlands|Brownhills'
local ref={latitude=52.64,longitude=-1.93,radiusKm=2,source='approved'}
assert(p.deepest({[path]=true,['~WHERE|England']=true})==path)
local a,b=p.deepest({[path]=true,['~WHERE|England|London']=true})
assert(a==nil and b=='conflict')
assert(p.reference(ref)=='52.640000,-1.930000')
assert(p.status(nil,'','',path,nil,ref)=='Missing GPS - Resolvable')
assert(p.status(nil,'','',path,'conflict',ref)=='Missing GPS - Unresolved')
assert(p.status({latitude=52.64,longitude=-1.93},p.reference(ref),'',path,nil,ref)=='Approximate GPS')
assert(p.status({latitude=52.65,longitude=-1.93},p.reference(ref),'',path,nil,ref)=='Manually adjusted')
ref.radiusKm=4; assert(not p.reference(ref))
assert(p.ratingPair('5',3)=='5:3' and not p.ratingPair('4',3))
print('Geographic quality and rating opportunity policy passed')
