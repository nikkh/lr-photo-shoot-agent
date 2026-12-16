local c=dofile('ShootAgent.lrplugin/Colour.lua')
local r={ImageColour='Green',BackgroundColour='Green',SecondaryColour='Brown'}
local t=c.parse(r)
assert(t.backgroundColour=='Green' and t.imageColour=='Green' and t.secondaryColour=='Brown')
assert(c.same(t,c.parse(r)))
r.BackgroundColour='No Distinct Background'; r.SecondaryColour=''
assert(c.parse(r).backgroundColour=='No Distinct Background')
r.ImageColour='chartreuse'; assert(not pcall(c.parse,r))
r.ImageColour='Green'; r.SecondaryColour='Green'; assert(not pcall(c.parse,r))
r.SecondaryColour=''; r.BackgroundColour=''; assert(not pcall(c.parse,r))
print('Colour schema tests passed')
