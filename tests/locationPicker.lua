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

-- Real review and picker logic with five independent photo records.
local group,probes={},{}
local groupIssue={key='gps-repeated-test',category='Metadata conflict',status='Open',reason='Check location',incorrect='',proposed=''}
for i=1,5 do
    local photo=setmetatable({data={gpsStatus='Approximate GPS'},gps={latitude=i,longitude=2},keywords={old},city='Old Town',localIdentifier=i},{__index=p})
    ledger.write(photo,{groupIssue})
    group[i]=photo
end
local function batch(list)
    local snapshots={}
    for i,photo in ipairs(list) do snapshots[i]=model.read(photo) end
    return review.runNow('location',list,snapshots,nil,groupIssue.key)
end
local expected=5
local testMode='cancel'
local notices=0
function dialogs.message(title)
    assert(title=='Different location keywords')
    notices=notices+1
end
function dialogs.presentModalDialog(d)
    local props=d.contents.bind_to_object
    if d.title=='Specify different location' then
        probes.picker=(probes.picker or 0)+1
        assert(props.old==r.incorrect and d.contents[1].title:find(expected..' photos'))
        props.query='North Port';props.observers.query()
        assert(props.choice==base..'North County|Port')
        return 'ok'
    end
    assert(d.title=='Confirm geographic metadata' and d.actionVerb=='Apply to '..expected..' photos')
    assert(d.contents[3].title:find('Old Town') and d.contents[5].title:find('approximate GPS'))
    probes.preview=(probes.preview or 0)+1
    if testMode=='cancel' then return 'cancel' end
    if testMode=='stale' then group[5].city='Changed' end
    return 'ok'
end
assert(not batch(group) and prepared==4)
group[5].keywords={port}
assert(not batch(group) and notices==1 and prepared==4)
group[5].keywords={old}
testMode='stale'
assert(not pcall(batch,group))
group[5].city='Old Town'
for _,photo in ipairs(group) do
    assert(photo.keywords[1]==old and ledger.unpack(ledger.read(photo))[1].status=='Open')
end
testMode='apply'
expected=2
assert(batch({group[2],group[4]}))
for i,photo in ipairs(group) do
    assert(photo.keywords[1]==(i%2==0 and port or old))
    assert(ledger.unpack(ledger.read(photo))[1].status==(i%2==0 and 'Resolved' or 'Open'))
    photo.keywords={old};photo.city='Old Town'
    ledger.write(photo,{groupIssue})
end
expected=5
probes={}
local previous=finished
assert(batch(group))
assert(probes.picker==1 and probes.preview==1 and finished==previous+1)
for i,photo in ipairs(group) do
    assert(photo.keywords[1]==port and photo.city=='Port' and photo.gps.latitude==i and photo.gps.longitude==2)
    assert(ledger.unpack(ledger.read(photo))[1].status=='Resolved')
end
print('Five-photo location replacement, subset, GPS, cancellation, mixed and stale checks passed')

-- A manual choice has no GPS candidate text. Keep the selected keyword identity
-- even if a same-named place also exists directly under the UK root.
local uk=keyword('United Kingdom',root)
local scotland=keyword('Scotland',uk)
local aviemore=keyword('Aviemore',scotland)
keyword('Aviemore',uk)
local path='~WHERE|United Kingdom|Scotland|Aviemore'
local originalCreated=created
local function confirmUK(d)
    local v=d.contents.bind_to_object
    if d.title=='Specify different location' then
        v.query='Scotland Aviemore';v.observers.query()
        assert(v.choice==path)
        return 'ok'
    end
    assert(d.title=='Confirm geographic metadata')
    assert(v.country=='United Kingdom' and v.state=='Scotland' and v.city=='Aviemore' and v.location=='','Incorrect UK defaults')
    return 'ok'
end
dialogs.presentModalDialog=confirmUK
reset()
p.country='United Kingdom';p.stateProvince='Aviemore';p.city='';p.location='Old detail'
run()
assert(p.keywords[1]==aviemore and p.stateProvince=='Scotland' and p.city=='Aviemore' and p.location=='')
for _,photo in ipairs(group) do
    photo.keywords={old}
    ledger.write(photo,{groupIssue})
end
assert(batch(group))
for i,photo in ipairs(group) do
    assert(#photo.keywords==1 and photo.keywords[1]==aviemore)
    assert(photo.country=='United Kingdom' and photo.stateProvince=='Scotland' and photo.city=='Aviemore')
    assert(photo.gps.latitude==i and photo.gps.longitude==2)
end
assert(created==originalCreated)
local function checkUK(suffix,state,city,detail)
    local values=mod('Location').reviewDefaults('~WHERE|United Kingdom|'..suffix,{})
    assert(values.state==state and values.city==city and values.location==detail,suffix)
end
checkUK('Scotland','Scotland','','')
checkUK('Scotland|Isle of Skye|Carbost','Scotland','Isle of Skye','Carbost')
checkUK('Wales|Tenby','Wales','Tenby','')
checkUK('Northern Ireland|Belfast','Northern Ireland','Belfast','')
checkUK('England|Derbyshire','Derbyshire','','')
checkUK('England|West Midlands|Walsall|Brownhills','West Midlands','Walsall','Brownhills')
print('UK region, locality, same-name keyword identity and group writes passed')

-- Species decisions use the same journal and write gate as location corrections.
local what=keyword('~WHAT')
local birds=keyword('bird',keyword('~Animals',keyword('~Living Things',what)))
local crow=keyword('Carrion Crow',birds)
local raven=keyword('Raven',birds)
local birdPath='~WHAT|~Living Things|~Animals|bird|'
local birdIssue={key='species-identification',category='Identification',status='Open',reason='Check at full resolution',
    proposed=birdPath..'Jackdaw',incorrect=birdPath..'Carrion Crow'}
function cat:getKeywords()return {root,what}end
local newBird
function cat:createKeyword(name,_,_,parent)
    assert(name=='Jackdaw' and parent==birds and not newBird)
    newBird=keyword(name,parent);return newBird
end
local function resetBird(photo)
    photo.keywords={crow,aviemore}
    ledger.write(photo,{birdIssue,extra})
end
local function birdDecision(action,list)
    list=list or {p}
    local snaps={}
    for j,photo in ipairs(list) do snaps[j]=model.read(photo) end
    return review.runNow(action,list,snaps,nil,birdIssue.key)
end
function p:removeKeyword(k)assert(k==crow);table.remove(self.keywords,1)end
function dialogs.confirm()error('Unexpected confirmation')end
resetBird(p)
assert(birdDecision('keepSpecies'))
assert(p.keywords[1]==crow and #p.keywords==2 and not newBird)
local records=ledger.unpack(ledger.read(p))
assert(records[1].status=='Declined' and records[2].status=='Open')
resetBird(p)
local confirm='cancel'
function dialogs.confirm(title,msg)
    assert(title=='Replace Carrion Crow with Jackdaw?' and msg:find('Create and assign'))
    return confirm
end
assert(not birdDecision('useSpecies') and p.keywords[1]==crow and not newBird)
confirm='ok'
assert(birdDecision('useSpecies') and newBird and p.keywords[2]==newBird and p.keywords[1]==aviemore)
assert(p.gps.latitude==1 and ledger.unpack(ledger.read(p))[2].status=='Open')
resetBird(p)
local picker='cancel'
function dialogs.presentModalDialog(d)
    assert(d.title=='Specify different species')
    local v=d.contents.bind_to_object
    v.query='rav';v.observers.query()
    assert(v.choice==birdPath..'Raven')
    return picker
end
assert(not birdDecision('chooseSpecies') and p.keywords[1]==crow)
picker='ok'
function dialogs.confirm(title,msg)
    assert(title=='Replace Carrion Crow with Raven?' and msg:find('Use existing keyword'))
    return 'ok'
end
resetBird(group[1]);resetBird(group[2])
assert(birdDecision('chooseSpecies',{group[1],group[2]}))
for i=1,2 do assert(group[i].keywords[2]==raven and group[i].keywords[1]==aviemore) end
p.keywords={raven}
assert(not pcall(birdDecision,'keepSpecies'))
assert(not pcall(birdDecision,'useSpecies'))
assert(ledger.unpack(ledger.read(p))[1].status=='Open')
print('Species keep, replace, cancel, existing group replacement, stale assignment and issue isolation passed')
resetBird(p)
local chosenBird
function cat:createKeyword(name,_,_,parent)
    assert(parent==birds and name=='Rook')
    chosenBird=keyword(name,parent)
    return chosenBird
end
function dialogs.presentModalDialog(d)
    local v=d.contents.bind_to_object
    v.query='Rook';v.observers.query()
    assert(v.choice=='' and v.results[2].value==birdPath..'Rook')
    v.choice=v.results[2].value
    return 'ok'
end
function dialogs.confirm(title,msg)
    assert(title=='Replace Carrion Crow with Rook?' and msg:find('Create and assign'))
    return 'ok'
end
assert(birdDecision('chooseSpecies') and chosenBird and p.keywords[2]==chosenBird)
print('Explicit species creation in original branch passed')

local plants=keyword('~Plants',birds:getParent():getParent())
local trees=keyword('tree',plants)
local rowan=keyword('Rowan',trees)
local rowanPath='~WHAT|~Living Things|~Plants|tree|Rowan'
local food={key='identification.plant.perch-tree',category='Subject identification',status='Open',
    reason='Identify the tree the bird is perched in.',proposed='',incorrect=''}
local function resetPlant(photo)
    photo.keywords={raven,aviemore}
    ledger.write(photo,{food,extra})
end
local function plantDecision(list)
    local snapshots={}
    for i,photo in ipairs(list) do snapshots[i]=model.read(photo) end
    return review.runNow('choosePlant',list,snapshots,nil,food.key)
end
for _,photo in ipairs(group) do resetPlant(photo) end
local plantPicker='cancel'
local adding=false
function dialogs.presentModalDialog(d)
    assert(d.title=='Choose plant')
    local v=d.contents.bind_to_object
    v.query=adding and 'tree' or 'Rowan';v.observers.query()
    assert(v.choice==(adding and rowanPath:match('^(.*)|') or rowanPath))
    if adding then v.create=true;v.child='Crab apple' end
    return plantPicker
end
assert(not plantDecision(group) and #group[1].keywords==2)
plantPicker='ok'
function dialogs.confirm(title,msg)
    assert(title=='Assign plant keyword?' and msg:find('Rowan',1,true) and msg:find('5 photos',1,true))
    return 'cancel'
end
assert(not plantDecision(group) and #group[1].keywords==2)
function dialogs.confirm(title,msg)
    assert(title=='Assign plant keyword?' and msg:find('Assign existing keyword',1,true))
    return 'ok'
end
assert(plantDecision(group))
for i,photo in ipairs(group) do
    assert(photo.keywords[1]==raven and photo.keywords[2]==aviemore and photo.keywords[3]==rowan)
    local records=ledger.unpack(ledger.read(photo))
    assert(records[1].status=='Resolved' and records[2].status=='Open')
    assert(photo.gps.latitude==i and photo.gps.longitude==2)
    resetPlant(photo)
end
adding=true
local crab
function cat:createKeyword(name,_,_,parent)
    assert(not crab and name=='Crab apple' and parent==trees)
    crab=keyword(name,parent)
    return crab
end
function dialogs.confirm(title,msg)
    assert(title=='Assign plant keyword?' and msg:find('Create and assign',1,true) and msg:find('2 photos',1,true))
    return 'ok'
end
assert(plantDecision({group[2],group[4]}) and crab)
for i,photo in ipairs(group) do
    local selected=(i==2 or i==4)
    assert(photo.keywords[3]==(selected and crab or nil))
    assert(ledger.unpack(ledger.read(photo))[1].status==(selected and 'Resolved' or 'Open'))
end
print('Shared food-plant picker, cancellations, creation and review isolation passed')
