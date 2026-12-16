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
local function match(t,a,n)
    if t.combine then
        local result=t.combine=='intersect'
        for _,v in ipairs(t) do
            local m=match(v,a,n)
            if t.combine=='intersect' then result=result and m else result=result or m end
        end
        return result
    elseif t.criteria=='fileFormat' then return true
    elseif t.criteria=='rating' then return t.value==n
    else assert(t.criteria:match('aiRating$')); return tostring(a)==t.value end
end
for a=0,5 do for n=0,5 do
    local expected={a==n,a~=n,a>n,a<n,math.abs(a-n)>=2}
    for i,rating in ipairs(rules.ratings) do assert(match(rating[2],a,n)==(a>0 and expected[i]),rating[1]) end
end end
print('Catalogue quality policy and rating rules passed')
