_PLUGIN={path='ShootAgent.lrplugin'}
local sdk,cat,dialogs={},{},{}
function import(n)return sdk[n] or {} end
sdk.LrApplication={activeCatalog=function()return cat end}
sdk.LrDialogs=dialogs
sdk.LrPathUtils={child=function(a,b)return a..'/'..b end}
sdk.LrPrefs={prefsForPlugin=function()return {batchRoot='mock'}end}
sdk.LrFileUtils={exists=function()return 'directory'end}
sdk.LrFunctionContext={callWithContext=function(_,fn)fn({})end}
sdk.LrView={bind=function(k)return k end,osFactory=function()
    return setmetatable({control_spacing=function()return 8 end},{__index=function()return function(_,v)return v end end})
end}
sdk.LrBinding={makePropertyTable=function()
    local callbacks={}
    return {addObserver=function(_,name,fn)callbacks[name]=fn end,observers=callbacks}
end}
local real=dofile
local prepared,finished=0,0
function dofile(path)
    if path:match('/QualityIndex.lua$') then return {refresh=function()end} end
    if path:match('/RecoveryJournal.lua$') then return {
        prepare=function()prepared=prepared+1;return {} end,verifyBefore=function()end,
        finish=function()finished=finished+1 end} end
    return real(path)
end
local function mod(n)return dofile(_PLUGIN.path..'/'..n..'.lua')end
local review,ledger,model=mod('Review'),mod('ReviewIssues'),mod('StudioModel')
local id=0
local function keyword(name,parent)
    id=id+1
    local k={localIdentifier=id,children={}}
    function k:getParent()return parent end
    function k:getName()return name end
    function k:getAttributes()return {} end
    function k:getChildren()return self.children end
    function k:getSynonyms()return {}end
    if parent then table.insert(parent.children,k)end
    return k
end
local root=keyword('~WHERE')
local country=keyword('Exampleland',root)
local north=keyword('North County',country)
local south=keyword('South County',country)
local old=keyword('Old Town',south)
local port=keyword('Port',north)
keyword('Port',south)
keyword('Other',keyword('~WHO',root))
function cat:getKeywords()return {root,keyword('~WHAT')}end
function cat:withWriteAccessDo(_,fn)fn();return 'executed'end
local created=0
function cat:createKeyword(name,_,_,parent)
    assert(parent==north and name=='New Town')
    created=created+1
    return keyword(name,parent)
end
local p={data={},keywords={old},gps={latitude=1,longitude=2}}
function p:getPropertyForPlugin(_,k)return self.data[k]end
function p:setPropertyForPlugin(_,k,v)self.data[k]=v end
function p:getRawMetadata(k)return self[k]end
function p:getFormattedMetadata(k)return self[k]end
function p:setRawMetadata(k,v)assert(k~='gps');self[k]=v end
function p:removeKeyword(k)assert(k==old);self.keywords={}end
function p:addKeyword(k)table.insert(self.keywords,k)end
local base='~WHERE|Exampleland|'
local r={key='location-conflict',category='Location',status='Open',reason='Check',proposed=base..'North County',incorrect=base..'South County|Old Town'}
local extra={key='other',category='Species',status='Open',reason='Other',proposed='',incorrect=''}
local function reset()
    p.keywords={old}
    ledger.write(p,{r,extra})
end
local function run()
    review.runNow('location',{p},{model.read(p)},nil,r.key)
end
local mode
function dialogs.presentModalDialog(d)
    local v=d.contents.bind_to_object
    if d.title=='Specify different location' then
        assert(v.old==r.incorrect)
        local function search(q)v.query=q;v.observers.query()end
        search('Other');assert(v.choice=='' and #v.results==1)
        search('South County')
        assert(v.choice==base..'South County' and v.results[1].value==v.choice and #v.results==3)
        search('south c')
        assert(v.results[2].value==base..'South County')
        search('Port');assert(v.choice=='' and #v.results==3)
        search('nOrTh  PORT');assert(v.choice==base..'North County|Port')
        if mode=='cancel' then return 'cancel' end
        if mode=='new' or mode=='reuse' or mode=='invalid' then
            search('North County')
            v.choice=base..'North County'
            v.create=true
            v.child=mode=='new' and ' New Town ' or mode=='invalid' and 'bad|name' or 'port'
        end
        return 'ok'
    end
    assert(d.title=='Confirm geographic metadata')
    assert(v.country=='Exampleland' and v.state=='North County')
    assert(v.city==(mode=='new' and 'New Town' or 'Port'))
    if mode=='back' then return 'cancel' end
    return 'ok'
end
function dialogs.message(title)
    assert(mode=='invalid' and title=='Check the location')
    mode='cancel'
end
reset()
for _,m in ipairs({'cancel','invalid','back'}) do
    mode=m;run();assert(prepared==0 and created==0 and p.keywords[1]==old)
end
for _,m in ipairs({'existing','reuse','new'}) do
    mode=m;reset();run()
    assert(#p.keywords==1 and p.gps.latitude==1 and p.gps.longitude==2)
    if m=='new' then assert(p.keywords[1]:getName()=='New Town') else assert(p.keywords[1]==port)end
    local rows=ledger.unpack(ledger.read(p))
    assert(rows[1].status=='Resolved' and rows[2].status=='Open')
end
assert(created==1 and prepared==3 and finished==3)
print('Location search, duplicate names, existing and new choices, GPS preservation, cancellation and issue isolation passed')

r.proposed=base..'North County|Port'
reset()
local function direct(action)
    return review.runNow(action,{p},{model.read(p)},action=='keepLocation' and r.incorrect or nil,r.key)
end
assert(not pcall(direct,'keepLocation')) -- another issue is still open
ledger.write(p,{r})
local before=p.city
assert(direct('keepLocation'))
assert(p.keywords[1]==old and p.city==before and prepared==3)
assert(ledger.unpack(ledger.read(p))[1].status=='Resolved')
ledger.write(p,{r})
mode='back'
direct('useLocation')
assert(ledger.unpack(ledger.read(p))[1].status=='Open' and p.keywords[1]==old and prepared==3)
mode='existing'
direct('useLocation')
assert(p.keywords[1]==port and p.city=='Port' and prepared==4 and finished==4)
assert(p.gps.latitude==1 and p.gps.longitude==2)
ledger.write(p,{r})
assert(not pcall(direct,'useLocation') and not pcall(direct,'keepLocation'))
local copy=mod('ReviewCopy')
local nation,town=copy.localityDefault('~WHERE|United Kingdom|Scotland|Exampletown','GPS candidate Exampletown and harbour scene.')
assert(nation=='Scotland' and town=='Exampletown')
assert(not copy.localityDefault('~WHERE|United Kingdom|England|Example County','GPS candidate Exampletown and harbour scene.'))
print('Use, keep, stale location, short locality path and GPS protection passed')
