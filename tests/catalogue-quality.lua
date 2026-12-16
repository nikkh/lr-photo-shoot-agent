local p=dofile('ShootAgent.lrplugin/QualityPolicy.lua')
local root='~WHAT|~Living Things|~Animals|bird'
local kestrel=root..'|Kestrel'
local group='~WHAT|~Living Things|~Animals'
local index={[root]={children=1},[kestrel]={children=0},[group]={children=1}}
local f,d,r=p.parents(index,{[root]=true})
assert(f:find('identifybird',1,true) and #r==1 and not r[1].removable)
f,d,r=p.parents(index,{[root]=true,[kestrel]=true})
assert(f:find('redundantparent',1,true) and #r==1 and r[1].removable)
f,d,r=p.parents(index,{[kestrel]=true})
assert(f=='audited' and #r==0)
f,d,r=p.parents(index,{[group]=true,[kestrel]=true})
assert(f:find('organisationparent',1,true) and not r[1].removable)
assert(not p.eligible('~WHAT|~Living Things|~Pets|dog'))
assert(not p.descendant(root,root..'s|Kestrel'))
local genre={['~PHOTOGRAPHY|~Genre|landscape photography']=true}
assert(p.intentCandidate({photographicIntent='Undetermined',intentOverride=''},genre))
assert(not p.intentCandidate({photographicIntent='Undetermined',intentOverride='Undetermined'},genre))
assert(not p.intentCandidate({photographicIntent='Personal snapshot'},genre))
assert(not p.intentCandidate({photographicIntent='Undetermined'},{['~PHOTOGRAPHY|~Genre|portrait photography']=true}))
local rules=dofile('ShootAgent.lrplugin/QualityRules.lua')
local function match(t,a,n,pick,label,video)
    if t.combine then
        local result=t.combine=='intersect'
        for _,v in ipairs(t) do
            local m=match(v,a,n,pick,label,video)
            if t.combine=='intersect' then result=result and m else result=result or m end
        end
        return result
    elseif t.criteria=='fileFormat' then return not video
    elseif t.criteria=='pick' then return pick==t.value
    elseif t.criteria=='labelColor' then return label==t.value
    elseif t.criteria=='rating' then return t.value==n
    else assert(t.criteria:match('aiRating$')); return tostring(a)==t.value end
end
for a=0,5 do for n=0,5 do
    local expected={a==n,a~=n,a>n,a<n,math.abs(a-n)>=2}
    for i,rating in ipairs(rules.ratings) do assert(match(rating[2],a,n,1,3,false)==(a>0 and expected[i]),rating[1]) end
end end
print('Catalogue quality policy and rating rules passed')

for _,defs in ipairs({rules.health,rules.ratings}) do
    for _,d in ipairs(defs) do
        assert(d[2].combine=='intersect')
        assert(d[2][1].criteria=='pick' and d[2][1].operation=='==' and d[2][1].value==1)
        assert(d[2][2].criteria=='labelColor' and d[2][2].operation=='==' and d[2][2].value==3)
        assert(d[2][3].criteria=='fileFormat' and d[2][3].operation=='!=' and d[2][3].value=='VIDEO')
    end
end
for _,d in ipairs(rules.ratings) do
    for a=1,5 do for n=0,5 do
        assert(not match(d[2],a,n,-1,3,false))
        assert(not match(d[2],a,n,0,3,false))
        assert(not match(d[2],a,n,1,2,false))
        assert(not match(d[2],a,n,1,3,true))
    end end
end
print('Workflow eligibility tests passed')

local mammal='~WHAT|~Living Things|~Animals|mammal'
local dog=mammal..'|dog'
local puppy=dog..'|puppy'
local deer=mammal..'|deer'
local red=deer..'|Red Deer'
local idx={[mammal]={children=2},[dog]={children=1},[puppy]={children=0},[deer]={children=1},[red]={children=0}}
local function has(flags,token) return (' '..flags..' '):find(' '..token..' ',1,true)~=nil end
local flags,details,rows=p.parents(idx,{[dog]=true})
assert(has(flags,'directparent') and not has(flags,'unresolvedparent') and not has(flags,'identifymammal'))
assert(rows[1].kind=='sufficient identification')
flags=p.parents(idx,{[mammal]=true})
assert(has(flags,'identifymammal'))
flags=p.parents(idx,{[mammal]=true,[dog]=true})
assert(has(flags,'redundantparent') and not has(flags,'identifymammal'))
flags=p.parents(idx,{[dog]=true,[puppy]=true})
assert(has(flags,'redundantparent') and not has(flags,'identifymammal'))
flags=p.parents(idx,{[dog]=true,[deer]=true})
assert(has(flags,'identifymammal'))
flags=p.parents(idx,{[deer]=true},{[deer:lower()]='sufficient'})
assert(not has(flags,'unresolvedparent') and has(flags,'directparent'))
flags=p.parents(idx,{[dog]=true},{[dog:lower()]='broad'})
assert(has(flags,'identifymammal'))
assert(p.completeness('~WHAT|~Objects|dog')=='sufficient')
print('Semantic identification completeness tests passed')

local glass='~WHAT|~Objects|glassware'
local idx2={[glass]={children=1},[root]={children=0}}
local ff=p.parents(idx2,{[glass]=true})
assert(has(ff,'directparent') and not has(ff,'unresolvedparent'))
ff=p.parents(idx2,{[root]=true},nil,'Photographic work')
assert(has(ff,'identifybird') and not has(ff,'directparent'))
ff=p.parents(idx2,{[root]=true},nil,'Personal snapshot')
assert(not has(ff,'identifybird'))
print('Positive refinement policy passed')
