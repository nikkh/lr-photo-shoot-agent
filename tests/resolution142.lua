local fs=dofile('tests/support/filesystem.lua')
-- Run from release root in a fresh texlua process. Uses synthetic photos only.
_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={LrPathUtils={child=function(a,b) return a..'/'..b end},LrPrefs={prefsForPlugin=function()return {} end}}
function import(n) return sdk[n] or {} end
local function mod(n) return dofile(_PLUGIN.path..'/'..n..'.lua') end
local engine=mod('GeoResolution')
local journal=mod('RecoveryJournal')
local ledger=mod('ReviewIssues')
local gps=mod('GeoQualityPolicy')
local index={}
local function keyword(path)
    if index[path] then return index[path] end
    local pp=path:match('^(.*)|')
    local parent=pp and keyword(pp)
    local k={localIdentifier=path,getName=function()return path:match('[^|]+$')end,getParent=function()return parent end,getAttributes=function()return {}end}
    k.children={}
    function k:getChildren() return self.children end
    if parent then table.insert(parent.children,k) end
    index[path]=k;return k
end
local cat={getPath=function()return 'test' end,createKeyword=function(_,name,_,_,parent)return keyword(parent.localIdentifier..'|'..name)end}
function cat:withWriteAccessDo(_,fn) fn();return 'executed' end
function cat:getKeywords() return {index['~WHERE']} end
local function photo(r)
    local raw={uuid='uuid'..r.id,pickStatus=1,colorNameForLabel='green',dateTimeOriginalISO8601=r.iso,keywords={}}
    for path in (r.assigned or r.path):gmatch('[^\n]+') do table.insert(raw.keywords,keyword(path)) end
    if r.old~='' then raw.gps=gps.decode(r.old) end
    local props={classifiedBatch=r.batch,gpsStatus=r.gpsState,reviewStatus=r.state}
    local p={localIdentifier=r.id,raw=raw,props=props}
    function p:getRawMetadata(k)return self.raw[k] end
    function p:getFormattedMetadata(k)if k=='fileName' then return r.file end return self.raw[k] end
    function p:getPropertyForPlugin(_,k)return props[k] end
    function p:setRawMetadata(k,v)raw[k]=v end
    function p:setPropertyForPlugin(_,k,v)props[k]=v end
    function p:addKeyword(k)table.insert(raw.keywords,k) end
    function p:removeKeyword(k)for i,v in ipairs(raw.keywords)do if v==k then table.remove(raw.keywords,i);return end end end
    if r.mode=='review' then
        ledger.write(p,{{key=r.key,status='Open',category='Location',incorrect=r.remove,proposed=r.add,reason=r.reason},
            {key='other',category='Species',reason='Other issue',status='Open',incorrect='',proposed=''}})
    end
    return p
end
local function check(r)
    engine.validate(r)
    local p=photo(r)
    assert(engine.check(p,r))
    local before=journal.capture(p)
    local live=r.target and engine.moveIndex(cat) or {}
    if r.target then
        engine.stage(cat,engine.missing(live,{r}),function()end,function()end)
        live=engine.moveIndex(cat)
    end
    local expected=engine.write(p,r,live,cat)
    engine.verifyReview(p,r,expected)
    engine.verifyMove(p,r)
    engine.verifyGPS(p,r)
    if r.mode=='review' then
        local records=ledger.unpack(ledger.read(p))
        assert(records[1].status=='Resolved' and records[2].status=='Open' and p.props.reviewStatus=='Review required')
    end
    assert(not engine.check(p,r),'Reapplied '..r.id)
    local after=journal.capture(p)
    journal.apply(p,journal.plan({before=before,after=after},index))
    assert(journal.same(before,journal.capture(p)),'Restore failed '..r.id)
end
local function sample(mode)
    local r={id='1',file='example.jpg',iso='2025-01-01',batch='a',path='~WHERE|Test|A',mode=mode,old='',label='Test',source='Test',gps='45.000000,-2.123456'}
    if mode=='move' then r.target='~WHERE|Test|B' end
    if mode=='repair' then r.old='36.000000,0.000000' end
    if mode=='review' then r.key='loc';r.reason='Review';r.remove='~WHERE|Other';r.add='~WHERE|Test';r.gps=nil end
    return r
end
for _,k in ipairs({'fill','repair','move','review'})do check(sample(k)) end
local mixed=sample('repair')
mixed.target='~WHERE|Test|Destination'
assert(not pcall(engine.validate,mixed))
mixed.mode='correct'
check(mixed)
mixed.target=nil
check(mixed)
local protected=photo(mixed)
protected.raw.gps=nil
assert(not engine.check(protected,mixed))
protected.raw.gps=gps.decode('23.456000,1.000000')
assert(not engine.check(protected,mixed))
mixed.old=''
assert(not pcall(engine.validate,mixed))
assert(not journal.keywordIndex(cat)['~WHERE'])
assert(not pcall(engine.moveIndex,{getKeywords=function()return {} end}))
local root=index['~WHERE']
assert(not pcall(engine.moveIndex,{getKeywords=function()return {root,root} end}))
local move=sample('move')
move.gps=nil
check(move)
local deferred=photo(move)
local added,removed
function deferred:addKeyword(k) added=k end
function deferred:removeKeyword(k) removed=k end
engine.write(deferred,move,engine.moveIndex(cat),cat)
assert(not pcall(engine.verifyMove,deferred,move))
assert(removed==index[move.path] and added==index[move.target])
deferred.raw.keywords={added}
engine.verifyMove(deferred,move)
assert(deferred.props.gpsEvidence==move.target)
move.target='~WHERE|~Unknown|Example'
assert(not pcall(engine.preflight,engine.moveIndex(cat),move))
local r=sample('fill')
local p=photo(r)
p.raw.gps={latitude=1,longitude=2};assert(not engine.check(p,r))
p.raw.gps=nil;p.raw.pickStatus=0;assert(not engine.check(p,r))
p.raw.pickStatus=1;p.props.classifiedBatch='b';assert(not engine.check(p,r))
p.props.classifiedBatch='a';p.raw.dateTimeOriginalISO8601='2020';assert(not engine.check(p,r))
p.raw.dateTimeOriginalISO8601=r.iso;p:addKeyword(keyword('~WHERE|Other'));assert(not engine.check(p,r))
r.gps='95.000000,0.000000';assert(not pcall(engine.validate,r))
local private=io.open(_PLUGIN.path..'/PrivateGeoPlan.lua','rb')
if private then
    private:close()
    local rows=mod('PrivateGeoPlan')
    local seen={}
    for _,v in ipairs(rows)do assert(not seen[v.id]);seen[v.id]=true;check(v) end
    print(#rows..' plan rows simulated including restore and retry')
end
print('Resolution tests passed')
-- Run the menu with an isolated, synthetic plan and a real temporary journal.
local tmp=os.tmpname()
os.remove(tmp);assert(fs.mkdir(tmp))
local old=dofile
local sampleRow=sample('fill')
local target=photo(sampleRow)
local secondRow=sample('fill');secondRow.id='2'
local second=photo(secondRow)
local entries={target,second}
local answer='cancel'
local message,cleanup,preview
function dofile(path)
    if path:match('/PrivateGeoPlan.lua$') then return {sampleRow,secondRow} end
    return old(path)
end
function cat:getAllPhotos()return entries end
function cat:withWriteAccessDo(_,fn) fn();return 'executed' end
sdk.LrApplication={activeCatalog=function()return cat end}
sdk.LrUUID={generateUUID=function()return 'example' end}
sdk.LrTasks={pcall=pcall,startAsyncTask=function(fn)fn()end,yield=function()end}
sdk.LrFileUtils={exists=function(file)
    if file:match('/PrivateGeoPlan.lua$') then return 'file' end
    return fs.exists(file)
end}
sdk.LrBinding={makePropertyTable=function()return {}end}
sdk.LrView={bind=function(v)return v end,osFactory=function()return setmetatable({},{__index=function()return function(_,v)return v end end})end}
local audit=true
sdk.LrDialogs={presentModalDialog=function(d) d.contents.bind_to_object.audit=audit;return 'ok'end,runOpenPanel=function()return {tmp}end,
    confirm=function()return answer end,message=function(_,m)message=m end}
sdk.LrShell={revealInShell=function(path)preview=path end}
sdk.LrFunctionContext={callWithContext=function(_,fn)
    local ok,e=pcall(fn,{addCleanupHandler=function(_,c)cleanup=c end})
    if cleanup then cleanup();cleanup=nil end
    assert(ok,e)
end}
sdk.LrProgressScope=function()local function noop()end;return {setCancelable=noop,isCanceled=noop,setPortionComplete=noop,done=noop}end
local function run()
    message=nil;preview=nil
    mod('ResolveGeo')
    assert(preview,message);assert(os.remove(preview))
end
run();assert(not target.raw.gps and message:find('2 proposed') and message:find('No catalogue changes'),message)
audit=false
run();assert(not target.raw.gps and message:find('Finder'),message)
-- Raw GPS is invisible until the host returns from write access.
local pending
function target:setRawMetadata(k,v) assert(k=='gps');pending=v end
function cat:withWriteAccessDo(_,fn) fn();target.raw.gps=pending;return 'executed' end
answer='ok';run();assert(message:find('1 verified'),message)
assert(not second.raw.gps and not second.props.gpsAssigned)
entries={target}
local jp=tmp..'/Recovery-example.journal'
local rec=mod('RecoveryJournal').load(jp)[1]
assert(rec.before.gps=='' and rec.after.gps==sampleRow.gps)
run();assert(message:find('0 proposed'),message)
target.setRawMetadata=nil
function target:setRawMetadata(k,v) self.raw[k]=v end
journal.apply(target,journal.plan(rec,index))
assert(journal.same(journal.capture(target),rec.before))
for _,ext in ipairs({'','.after','.applied'})do assert(os.remove(jp..ext))end
pending=nil
function target:setRawMetadata() end
answer='ok';run();assert(message:find('expected GPS') and message:find('found empty'),message)
assert(mod('RecoveryJournal').load(jp)[1].after.gps=='')
for _,ext in ipairs({'','.after','.applied'})do assert(os.remove(jp..ext))end
-- Reproduce a host that only exposes new keyword objects after commit.
sampleRow=sample('repair');sampleRow.mode='correct';sampleRow.target='~WHERE|Test|Nested|New'
secondRow=sample('repair');secondRow.mode='correct';secondRow.id='2'
target=photo(sampleRow);second=photo(secondRow);entries={target,second}
local queued,commits=nil,0
function cat:createKeyword(name,_,_,parent)
    assert(not queued)
    queued=parent.localIdentifier..'|'..name
    return setmetatable({},{__index=function() error('premature keyword access') end})
end
function cat:withWriteAccessDo(_,fn)
    fn()
    if queued then keyword(queued);queued=nil end
    commits=commits+1
    return 'executed'
end
sdk.LrDialogs.presentModalDialog=function(d)
    local v=d.contents.bind_to_object
    v.audit=audit;v.single=false;v.mode='correct';return 'ok'
end
audit=true;run();assert(commits==0)
audit=false;answer='cancel';run();assert(commits==0)
answer='ok';run();assert(message:find('2 verified') and commits==3,message)
local records=mod('RecoveryJournal').load(jp)
for i,e in ipairs(records) do
    assert(e.after.gps==sampleRow.gps)
    if i==1 then assert(e.after['keyword:'..sampleRow.target] and not e.after['keyword:'..sampleRow.path])
    else assert(e.after['keyword:'..sampleRow.path] and not e.after['keyword:'..sampleRow.target]) end
    journal.apply(entries[i],journal.plan(e,index))
    assert(journal.same(journal.capture(entries[i]),e.before))
end
for _,ext in ipairs({'','.after','.applied'})do assert(os.remove(jp..ext))end
sampleRow.target="~WHERE|Test|Invisible";secondRow.target=sampleRow.target
function cat:createKeyword()return true end
run();assert(message:find("No photos written") and message:find("Invisible"),message)
for i,e in ipairs(records)do assert(journal.same(journal.capture(entries[i]),e.before)) end
assert(os.remove(jp))
-- Lightroom can defer all custom metadata until write access returns.
sampleRow=sample('review');secondRow=sample('review');secondRow.id='2'
target=photo(sampleRow);second=photo(secondRow);entries={target,second}
local only=ledger.unpack(ledger.read(second))
ledger.write(second,{only[1]})
local waiting={}
for _,p in ipairs(entries) do
    waiting[p]={}
    function p:setPropertyForPlugin(_,key,value) waiting[self][key]=value end
end
function cat:withWriteAccessDo(_,fn)
    fn()
    for _,p in ipairs(entries) do
        assert(ledger.unpack(ledger.read(p))[1].status=='Open')
        for k,v in pairs(waiting[p]) do p.props[k]=v end
    end
    return 'executed'
end
sdk.LrDialogs.presentModalDialog=function(d)
    local v=d.contents.bind_to_object
    v.audit=false;v.single=false;v.mode='review';return 'ok'
end
run();assert(message:find('2 verified'),message)
assert(target.props.reviewStatus=='Review required' and second.props.reviewStatus=='Complete')
assert(ledger.unpack(ledger.read(target))[2].status=='Open')
local saved=mod('RecoveryJournal').load(jp)
for i,e in ipairs(saved) do
    assert(e.before.gps==e.after.gps and e.before['keyword:'..sampleRow.path]==e.after['keyword:'..sampleRow.path])
    entries[i].props.reviewIssueLedger=e.before.reviewIssueLedger
    entries[i].props.reviewStatus=e.before.reviewStatus
end
for _,ext in ipairs({'','.after','.applied'})do assert(os.remove(jp..ext))end
function cat:withWriteAccessDo(_,fn) fn();return 'executed' end
run();assert(message:find('No tracked photo changes') and message:find('stored review record'),message)
assert(os.remove(jp))
assert(fs.rmdir(tmp))
dofile=old
print('Menu preview, cancellation, apply, journal reload, repeat and recovery passed')
