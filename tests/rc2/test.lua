local q=dofile('ShootAgent.lrplugin/QualityPolicy.lua')
local t='~WHAT|~Living Things|~Plants|Tree'
local f='~WHAT|~Living Things|~Plants|Flower'
local b='~WHAT|~Living Things|~Animals|Bird'
local m='~WHAT|~Living Things|~Fungi|Mushroom'
local e='Study [Botanical subject: '..f..']'
local function run(paths,expected,ev,mode,genre,intent)
 local idx,d={},{}
 for _,p in ipairs(paths) do idx[p]={children=1}; d[p]=true end
 local flags,details=q.parents(idx,d,{},intent or 'Photographic work',ev,mode,genre)
 local a={}
 for x in flags:gmatch('identify%w+') do a[#a+1]=x end
 assert(table.concat(a,' ')==expected,flags)
 return details
end
run({t},'')
run({t,b},'identifybird')
assert(run({t,f},'identifyplant',e):find('no botanical subject evidence: '..t,1,true))
run({t},'',e)
run({t},'identifyplant',nil,nil,true)
run({t},'','[Botanical: none]',nil,true)
run({t,f},'',nil,nil,true)
run({t},'identifyplant',nil,'Include')
run({f},'',e,'Dismiss')
run({f},'',e,nil,false,'Personal snapshot')
run({m},'identifyfungus','[Botanical subject: '..m..']')
assert(run({f,f..'|Rose'},'',e):find('potentially redundant'))
print('12 passed')
