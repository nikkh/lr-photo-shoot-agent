_PLUGIN={path='ShootAgent.lrplugin'}
local dialogue,summary,events={},nil,{}
local sdk={
    LrPathUtils={child=function(a,b)return a..'/'..b end},
    LrDialogs=dialogue,
    LrPrefs={prefsForPlugin=function()return {batchRoot='batch'}end},
    LrFileUtils={exists=function()return 'directory'end}
}
function import(name)return sdk[name] or {}end
local function keyword(name,parent,id)
    return {localIdentifier=id,getParent=function()return parent end,getName=function()return name end,
        getAttributes=function()return {}end}
end
local root=keyword('~WHERE')
local uk=keyword('United Kingdom',root)
local england=keyword('England',uk)
local county=keyword('West Midlands',england)
local town=keyword('Kingswinford',county,21)
local other=keyword('Dudley',county,22)
local path='~WHERE|United Kingdom|England|West Midlands|'
local function photo(id)
    local p={localIdentifier=id,keywords={},meta={pickStatus=1,colorNameForLabel='green'},flags={}}
    function p:getRawMetadata(k)if k=='keywords' then return self.keywords end;return self.meta[k]end
    function p:getFormattedMetadata(k)return self.meta[k]end
    function p:getPropertyForPlugin(_,k)return self.flags[k]end
    function p:setRawMetadata(k,v)assert(k~='gps');self.meta[k]=v end
    function p:addKeyword(k)table.insert(self.keywords,k)end
    function p:removeKeyword(k)
        for i,v in ipairs(self.keywords) do if v==k then table.remove(self.keywords,i);return end end
        error('Keyword missing')
    end
    return p
end
local p,q,r=photo(1),photo(2),photo(3)
p.meta.gps={latitude=1,longitude=2}
q.meta.city='Existing manual location'
r.keywords={other}
local chosen=path..'Kingswinford'
local approve=false
function dialogue.confirm(_,message)
    summary=message
    return approve and 'ok' or 'cancel'
end
function dialogue.message(_,message) summary=message end
local cat={}
function cat:withWriteAccessDo(_,fn)fn();return 'executed'end
local real=dofile
function dofile(filename)
    if filename:match('/ReviewSuggestions.lua$') then return {chooseCatalogueLocation=function(_,photos)
        assert(#photos>0);return chosen
    end} end
    if filename:match('/QualityIndex.lua$') then return {refresh=function(_,photos)
        events[#events+1]='refresh'
        for _,p in ipairs(photos) do p.flags.gpsStatus='Existing GPS';p.flags.geoQuality='consistent' end
    end,allDirect=function()return {}end} end
    if filename:match('/RecoveryJournal.lua$') then return {
        keywordIndex=function()return {[chosen]=town,[path..'Dudley']=other}end,
        capture=function(p)return {gps=p.meta.gps,city=p.meta.city}end,
        same=function(a,b)return a.gps==b.gps and a.city==b.city end,
        prepare=function()events[#events+1]='prepare';return {}end,
        verifyBefore=function()events[#events+1]='verify'end,
        finish=function()events[#events+1]='finish'end
    } end
    return real(filename)
end
local health=dofile(_PLUGIN.path..'/CatalogueHealth.lua')
health.setLocation(cat,{p,q,r})
assert(#p.keywords==0 and #events==0)
approve=true
local gps=p.meta.gps
health.setLocation(cat,{p,q,r})
assert(table.concat(events,',')=='prepare,verify,finish,refresh')
assert(p.keywords[1]==town and p.meta.city=='Kingswinford' and p.meta.stateProvince=='West Midlands')
assert(q.keywords[1]==town and q.meta.city=='Existing manual location')
assert(r.keywords[1]==other and p.meta.gps==gps)
p.keywords={town,other};r.keywords={other,town}
local matches,conflicts=health.conflictGroup({p,q,r})
assert(#matches==2 and #conflicts==2)
assert(not health.locationPlan({[chosen]=town,[path..'Dudley']=other},path:sub(1,-2)))
health.setLocation(cat,matches,conflicts)
assert(#p.keywords==1 and p.keywords[1]==town and #r.keywords==1 and r.keywords[1]==town)
assert(r.meta.city=='Kingswinford')
p.flags.gpsStatus='Approximate GPS'
health.recheck(cat,{p,q})
assert(summary:find('2 photos rechecked. 1 had a saved quality flag clear.',1,true))
print('Catalogue Health selection, location confirmation, native field and GPS preservation, and recheck passed')
