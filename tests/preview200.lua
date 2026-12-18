_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={}
function import(n)return sdk[n] or {} end
local function mod(s)return dofile(_PLUGIN.path..'/'..s..'.lua')end
local model,ledger=mod('StudioModel'),mod('ReviewIssues')
local info=mod('Info')
assert(#info.LrLibraryMenuItems==5)
for _,m in ipairs(info.LrLibraryMenuItems) do assert(loadfile(_PLUGIN.path..'/'..m.file)) end
local function issue(name)
    return {key='kind',category='Species',reason='Check '..name,proposed='~WHAT|Bird|Test',incorrect='',status='Open'}
end
local function photo(i,label)
    local p={localIdentifier=i,raw={colorNameForLabel=label or 'green',pickStatus=1,keywords={}},props={}}
    function p:getRawMetadata(k)return self.raw[k]end
    function p:getFormattedMetadata(k)if k=='fileName' then return 'test'..i..'.jpg' elseif k=='isoSpeedRating' then return i==1 and 'ISO 320' or '320' end end
    function p:getPropertyForPlugin(_,k)return self.props[k]end
    function p:setPropertyForPlugin(_,k,v)self.props[k]=v end
    ledger.write(p,{issue('example')})
    return p
end
local photos={}
for i=1,9 do photos[i]=photo(i) end
ledger.write(photos[8],{issue('different')})
local other=issue('second');other.key='another'
ledger.write(photos[9],{issue('example'),other})
local groups=model.group(photos,ledger)
assert(#groups==3 and #groups[1].items==7)
local samples={photo(1,'none'),photo(2,'yellow'),photo(3,'green'),photo(4,'red'),photo(5,'blue'),photo(6),photo(7)}
samples[6].raw.pickStatus=-1;samples[7].raw.isVideo=true
samples[1].raw.rating=4;samples[2].props.aiRating='5'
local s=model.stats()
for _,p in ipairs(samples)do model.add(s,p)end
assert(s.edit==1 and s.critique==2 and s.other==4 and s.manual==1 and s.strong==1 and s.aiStrong==1)
local function keyword(name,parent)
    return {getName=function()return name end,getParent=function()return parent end}
end
local project=keyword('Series',keyword('~Project',keyword('~PHOTOGRAPHY')))
samples[3].raw.keywords={project,keyword('Chapter',project),keyword('Other',keyword('~WHAT'))}
assert(model.projects(samples[3]).Series and not model.projects(samples[3]).Other)
local cat={getTargetPhoto=function()return photos[1]end,getTargetPhotos=function()return photos end,getAllPhotos=function()return photos end}
sdk.LrApplication={activeCatalog=function()return cat end}
sdk.LrTasks={startAsyncTask=function(fn)fn()end,pcall=pcall,yield=function()end}
sdk.LrPathUtils={child=function(a,b)return a..'/'..b end}
sdk.LrFunctionContext={callWithContext=function(_,fn)fn({})end}
sdk.LrBinding={makePropertyTable=function()
    local data,handlers={},{}
    function data:addObserver(k,fn)handlers[k]=fn end
    return setmetatable({},{__index=data,__newindex=function(_,k,v)
        local old=data[k];data[k]=v;if handlers[k] and v~=old then handlers[k]() end
    end})
end}
local controls={}
sdk.LrView={bind=function(v)return v end,osFactory=function()
    return setmetatable({},{__index=function(_,name)return function(_,v)
        if name=='push_button' then controls[v.title]=v.action end
        return v
    end end})
end}
-- Locate each scope relative to its action heading, since the two
-- keyword rows deliberately share the same three button captions.
local function scopes(d,label)
    local panel=d.contents[2][2]
    for _,section in ipairs(panel) do
        for _,row in ipairs(section) do
            if row[1] and row[1].title==label then
                local buttons=row[2]
                assert(section.spacing>=14 and row.spacing>=10 and buttons.spacing>=14)
                assert(#buttons==3 and buttons[1].title=='This photo')
                assert(buttons[2].title=='markedTitle' and buttons[2].enabled=='hasMarks')
                assert(buttons[1].width==buttons[2].width and buttons[2].width==buttons[3].width)
                assert(3*buttons[1].width+2*buttons.spacing==372)
                return buttons
            end
        end
    end
    error('Missing action '..label)
end
local frameNo,active,stopped=0,nil,nil
local function inspect(d,id,n)
    local v=d.contents.bind_to_object
    local left=d.contents[2][1]
    local function visible(stack)
        assert(stack.place=='overlapping')
        local current
        for _,view in ipairs(stack) do
            if v[view.visible] then assert(not current);current=view end
        end
        return assert(current)
    end
    local strip=left[3] and visible(left[3])
    assert(not stopped and visible(left[1]).photo==photos[id] and v.counter:find('test'..id..'.jpg',1,true))
    assert(v.info:match('ISO 320$') and not v.info:find('ISO ISO'))
    if n==1 then assert(not strip) else assert(#strip==n) end
    return v,strip
end
sdk.LrDialogs={message=function(_,m)error(m)end,stopModalWithResult=function(root,result)
    assert(root==active and not stopped);stopped=result
end,presentModalDialog=function(d)
    active=d.contents;stopped=nil
    frameNo=frameNo+1
    if frameNo==1 then
        local v,strip=inspect(d,1,5)
        controls['Mark group']()
        v.mark2=false
        strip[5][1]:mouse_down()
        inspect(d,5,5)
        controls.Next()
        inspect(d,6,2)
        strip[2][1]:mouse_down() -- hidden strip
        inspect(d,6,2)
        assert(v.mark6 and v.mark7)
        v.mark6=false;controls.Previous()
        inspect(d,5,5)
        assert(not v.mark2 and v.total=='5 marked in this group')
        v.group=2
    elseif frameNo==2 then
        local v=inspect(d,8,1)
        assert(v.total=='0 marked in this group')
        v.group=1
    else
        if frameNo==4 then inspect(d,2,2);return 'cancel' end
        local v=inspect(d,1,5)
        assert(v.total=='5 marked in this group')
        assert(v.markedTitle=='Marked (5)')
        scopes(d,'Decline keyword')[2].action()
        return assert(stopped)
    end
    return assert(stopped)
end}
local real=dofile
local called=false
function dofile(path)
    if path:match('/Review.lua$') then return {sharedEligible=function()return true end,runNow=function(mode,list,snapshots)
        assert(mode=='decline' and #list==5 and #snapshots==5)
        for i,id in ipairs({1,3,4,5,7}) do assert(list[i]==photos[id]) end
        called=true;return true
    end} end
    return real(path)
end
mod('VisualReview');assert(called)
-- Four photos, navigation to the fourth and back to the first, then Next and one decision.
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
local step=0
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil;step=step+1
    if step==2 then inspect(d,3,3);return 'cancel' end
    local v,strip=inspect(d,1,4)
    for i=1,4 do assert(strip[i][1].photo==photos[i])end
    assert(not v.previous and v.following)
    -- Use one callback, including when the last registered receiver
    -- is given the second thumbnail. No intermediate button events.
    local handler=strip[4][1].mouse_down
    for _,i in ipairs({2,3,4,1,3,2}) do
        handler(strip[i][1])
        inspect(d,i,4)
        assert(v['number'..i]=='▶ '..i and v.total=='0 marked in this group')
    end
    local message=sdk.LrDialogs.message
    local history
    sdk.LrDialogs.message=function(_,body)history=body end
    controls['Show details']()
    assert(history and not history:find('Thumbnail clicks'))
    sdk.LrDialogs.message=message
    handler({photo=photos[3]})
    inspect(d,3,4)
    handler({photo=photos[8]})
    assert(v.visible3 and v.counter:find('number'))
    strip[3][2][2].action()
    inspect(d,3,4)
    strip[1][2][2].action()
    for i=1,20 do
        strip[4][1]:mouse_down()
        inspect(d,4,4)
        assert(v.previous and not v.following and v.number4=='▶ 4')
        strip[1][2][2].action()
        inspect(d,1,4)
    end
    controls.Next()
    inspect(d,2,4)
    strip[4][1].mouse_down(strip[3][1])
    inspect(d,3,4)
    strip[4][1].mouse_down(strip[2][1])
    inspect(d,2,4)
    assert(v.total=='0 marked in this group')
    scopes(d,'Approve keyword')[1].action()
    return assert(stopped)
end
called=false
function dofile(path)
    if path:match('/Review.lua$') then return {sharedEligible=function()return true end,runNow=function(mode,list)
        assert(mode=='approve' and #list==1 and list[1]==photos[2]);called=true;return true
    end} end
    return real(path)
end
mod('VisualReview');assert(called and step==2)
print('Thumbnail sender, consecutive clicks, button navigation and decision target passed')
local message=sdk.LrDialogs.message
local warned=false
sdk.LrDialogs.message=function(title)assert(title=='No decision made');warned=true end
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil
    local v,strip=inspect(d,1,4)
    if warned then return 'cancel' end
    strip[2][1].mouse_down(nil)
    assert(v.counter:find('number'))
    return 'ok'
end
called=false
mod('VisualReview');assert(warned and not called)
sdk.LrDialogs.message=message
print('Unidentified click cannot commit')
dofile=real
local many={}
for i=1,51 do many[i]=photo(i) end
function cat:getTargetPhotos()return many end
local block=0
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil;block=block+1
    local v=d.contents.bind_to_object
    if block==1 then
        controls['Mark group']()
        for i=2,50 do controls.Next();assert(not stopped and v['visible'..i]) end
        controls.Next()
    elseif block==2 then
        assert(v.visible51 and v.mark51 and not v.following)
        v.mark51=false
        controls.Previous()
    else
        assert(block==3 and v.visible50 and v.total=='50 marked in this group')
        return 'cancel'
    end
    return assert(stopped)
end
mod('VisualReview');assert(block==3)
print('Large group boundary and marks passed')
local copy=mod('ReviewCopy')
local warning={key='gps-repeated-test',category='Metadata conflict',reason='Identical GPS coordinates occur across 999 photographs',incorrect='',proposed='',status='Open'}
local pair={photo(31),photo(32)}
local city=keyword('Exampletown',keyword('~WHERE'))
function city:getAttributes()return {}end
for _,p in ipairs(pair) do
    ledger.write(p,{warning})
    p.raw.keywords={city}
    p.raw.gps={latitude=1,longitude=2}
    p.props.gpsAssigned='1.000000,2.000000'
    p.props.gpsStatus='Approximate GPS'
    p.props.gpsEvidence='Town Park / obsolete source'
end
assert(#model.group(pair,ledger,copy.question)==1)
pair[2].raw.gps.latitude=3
assert(#model.group(pair,ledger,copy.question)==2)
assert(not copy.question(pair[2],warning):find('Town Park'))
assert(copy.question(pair[1],issue('bird')):find('Test'))
local conflict={key='location-conflict',category='Metadata conflict',proposed='',incorrect='',
    reason='Existing capture location Exampletown conflicts with GPS locality candidate River End; check locality.'}
local sample=photo(101)
sample.raw.keywords={city}
sample.raw.gps={latitude=1,longitude=2}
assert(copy.question(sample,conflict)=='Was this photo taken in Exampletown?')
local _,context=copy.context(sample,conflict)
assert(context:find('Keyword — Exampletown') and context:find('Earlier GPS suggestion — River End'))
sample.props.gpsStatus='Manually adjusted'
assert(not select(2,copy.context(sample,conflict)):find('River End'))
sample.raw.keywords={}
assert(copy.question(sample,conflict):find('GPS recorded'))
sample.raw.gps=nil
assert(copy.question(sample,conflict):find('No location recorded'))
function sample:getFormattedMetadata(k) if k=='city' then return 'South Bay' end end
assert(copy.question(sample,conflict):find('South Bay'))
print('Named location, GPS hint, manual adjustments and missing location cases passed')
local oldDialog,oldMessage=sdk.LrDialogs.presentModalDialog,sdk.LrDialogs.message
local seen=false
function cat:getTargetPhotos()return pair end
sdk.LrDialogs.presentModalDialog=function(d)
    local v=d.contents.bind_to_object
    assert(v.reason=='Was this photo taken at Town Park, Exampletown?')
    for _,item in ipairs(d.contents[1].items)do assert(not item.title:find('999'))end
    assert(not (v.reason..v.change..v.metadata):find('obsolete'))
    sdk.LrDialogs.message=function(_,body)assert(body:find('999'));seen=true end
    controls['Show details']()
    return 'cancel'
end
mod('VisualReview')
assert(seen and ledger.read(pair[1]):find('999'))
sdk.LrDialogs.presentModalDialog,sdk.LrDialogs.message=oldDialog,oldMessage
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
print('Plain questions, optional history, changed GPS and group separation passed')
-- Exercise actual review writes with only the catalogue gate and index mocked.
local session={}
for i=1,6 do
    local p=photo(100+i)
    ledger.write(p,{warning})
    p.raw.keywords={city}
    p.raw.gps={latitude=1,longitude=2}
    p.props.gpsAssigned='1.000000,2.000000'
    p.props.gpsStatus='Approximate GPS'
    p.props.gpsEvidence=(i==6 and 'Bridge' or 'Town Park')..' / source'
    session[i]=p
end
function cat:getTargetPhotos()return session end
local writes,refreshed,turn=0,0,0
function cat:withWriteAccessDo(_,fn)writes=writes+1;fn();return 'executed' end
function dofile(path)
    if path:match('/QualityIndex.lua$') then return {refresh=function(_,list)refreshed=refreshed+#list end} end
    return real(path)
end
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil;turn=turn+1
    local v=d.contents.bind_to_object
    assert(d.actionVerb=='Skip photo')
    if turn==1 then
        local buttons=scopes(d,'Confirm location')
        assert(v.markedTitle=='Marked (0)' and not v.hasMarks)
        buttons[2].action()
        assert(not stopped)
        v.mark2=true;v.mark4=true
        assert(v.markedTitle=='Marked (2)' and v.hasMarks)
        buttons[2].action()
    elseif turn==2 then
        assert(refreshed==2 and v.counter:find('test101.jpg',1,true))
        return 'ok'
    elseif turn==3 then
        assert(v.counter:find('test103.jpg',1,true))
        local buttons=scopes(d,'Confirm location')
        assert(buttons[3].title=='All 2 photos')
        buttons[3].action()
    elseif turn==4 then
        assert(refreshed==4 and v.reason:find('Bridge'))
        controls['Confirm location']()
    else error('unexpected frame') end
    return assert(stopped)
end
mod('VisualReview')
assert(turn==4 and writes==3 and refreshed==5)
for i,p in ipairs(session) do
    assert(ledger.unpack(ledger.read(p))[1].status==(i==1 and 'Open' or 'Resolved'))
    assert(p.raw.gps.latitude==1 and p.raw.keywords[1]==city)
end
local subject=session[1]
local review=mod('Review')
local function quick(snapshot)
    return review.runNow('resolve',{subject},{snapshot},'Was this photo taken at Town Park, Exampletown?')
end
local snapshot=model.read(subject)
subject.raw.gps.latitude=3
assert(not pcall(quick,snapshot))
subject.raw.gps.latitude=1
ledger.write(subject,{warning,issue('extra')})
assert(not pcall(quick,snapshot))
assert(not pcall(quick,model.read(subject)))
assert(writes==3)
dofile=real
print('Direct location decisions, skip, automatic advance and stale review protection passed')
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
-- Cancelling a confirmation keeps the selected photo and marks.
function cat:getTargetPhotos()return {subject}end
local attempts=0
function dofile(path)
    if path:match('/Review.lua$') then return {sharedEligible=function()return false end,
        runNow=function(mode,list)
            assert(mode=='individual' and list[1]==subject)
            attempts=attempts+1
            if attempts==2 then ledger.write(subject,{warning}) end
        end} end
    return real(path)
end
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil
    local v=d.contents.bind_to_object
    if attempts==2 then
        assert(v.change:find('Confirming clears'))
        return 'cancel'
    end
    assert(v.change:find('2 questions'))
    if attempts==0 then v.mark1=true else assert(v.mark1) end
    controls['Review individually…']()
    return assert(stopped)
end
mod('VisualReview')
assert(attempts==2)
dofile=real
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
print('Cancelled decision retains marks, remaining question shown individually')
-- This photo targets only the preview even when both are marked.
pair[2].raw.gps.latitude=1
function cat:getTargetPhotos()return pair end
local picked=0
function dofile(path)
    if path:match('/Review.lua$') then return {sharedEligible=function()return false end,
        runNow=function(mode,list,snapshots,quick,key)
            assert(mode=='location' and #list==#snapshots and not quick and key==warning.key)
            picked=picked+1
            if picked==1 then assert(#list==1 and list[1]==pair[2])
            elseif picked==2 then assert(#list==1 and list[1]==pair[1])
            else assert(#list==2 and list[1]==pair[1] and list[2]==pair[2]);return true end
        end} end
    return real(path)
end
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil
    local v=d.contents.bind_to_object
    local buttons=scopes(d,'Specify different location…')
    if picked==0 then
        controls['Mark group']()
        controls.Next()
        buttons[1].action()
    elseif picked==1 then
        assert(v.mark1 and v.mark2 and v.visible2)
        v.mark2=false
        buttons[2].action()
    else
        assert(v.mark1 and not v.mark2 and v.visible2)
        buttons[3].action()
    end
    return assert(stopped)
end
mod('VisualReview');assert(picked==3)
dofile=real
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
print('Location picker routes this photo, marked and all, retaining marks on cancellation')
-- Single location replacement shows only the three relevant choices.
local lone=photo(202)
lone.raw.keywords={city}
local swap={key='location-conflict',category='Location',reason='Check',status='Open',
    incorrect='~WHERE|Exampletown',proposed='~WHERE|New Port'}
ledger.write(lone,{swap})
function cat:getTargetPhotos()return {lone}end
local choices=0
function dofile(path)
    if path:match('/Review.lua$') then return {sharedEligible=function()return false end,
        runNow=function(mode,list,snapshots,check,key)
            assert(#list==1 and list[1]==lone and key==swap.key)
            choices=choices+1
            if choices==1 then assert(mode=='useLocation');return end
            assert(mode=='keepLocation' and check==swap.incorrect)
            return true
        end} end
    return real(path)
end
sdk.LrDialogs.presentModalDialog=function(d)
    active=d.contents;stopped=nil
    assert(not d.contents[2][1][3])
    local actions=d.contents[2][2][4]
    assert(#actions==3 and actions[1].title=='Use New Port…' and actions[2].title=='Keep Exampletown')
    assert(actions[3].title=='Specify different location…')
    actions[choices+1].action()
    return assert(stopped)
end
mod('VisualReview');assert(choices==2)
dofile=real
function cat:getTargetPhotos()return {photos[1],photos[2],photos[3],photos[4]}end
print('Named replacement actions and cancellation passed')
local noop=function()end
sdk.LrProgressScope=function()return {setCancelable=noop,setPortionComplete=noop,isCanceled=function()return false end,done=noop}end
sdk.LrDialogs.presentModalDialog=function(d)assert(d.contents.bind_to_object.report);return 'cancel'end
mod('PortfolioDashboard');mod('ShootDashboard')
print('Preview menu, grouping, exceptions, navigation, stages, projects and dashboards passed')
-- Simulate the renderer and exercise the real ZIP commands in a temporary folder.
local root=os.tmpname()
os.remove(root);assert(lfs.mkdir(root))
local message,revealed
function cat:getTargetPhotos()return samples end
sdk.LrDialogs.runOpenPanel=function()return {root} end
sdk.LrDialogs.message=function(_,m,kind) assert(kind~='critical',m);message=m end
sdk.LrShell={revealInShell=function(path)assert(message);revealed=path end}
sdk.LrUUID={generateUUID=function()return '12345678' end}
sdk.LrFileUtils={exists=function(p)return lfs.attributes(p,'mode')end,move=os.rename,createAllDirectories=function(p)
    local parent=p:match('^(.*)/')
    if not lfs.attributes(parent) then assert(lfs.mkdir(parent)) end
    return lfs.mkdir(p)
end}
sdk.LrTasks.execute=function(cmd)
    local status=os.execute(cmd);return (status==true or status==0) and 0 or 1
end
sdk.LrExportSession=function(opts)
    assert(#opts.photosToExport==3)
    local i=4
    return {renditions=function()return function()
        i=i-1
        if i>0 then return i,{photo=opts.photosToExport[i],waitForRender=function()
            local path=opts.exportSettings.LR_export_destinationPathPrefix..'/test.jpg'
            local f=assert(io.open(path,'wb'));f:write(tostring(i));f:close()
            return true,path
        end}end
    end end}
end
mod('CreativeExport')
assert(revealed and lfs.attributes(revealed,'size')>0)
local path=revealed:match('^(.*)/')
local function contents(file)
    local f=assert(io.open(path..'/'..file,'rb'));local text=f:read('*a');f:close();return text
end
local csv=contents('feedback.csv')
assert(csv:find('0001.jpg,none,Editing advice',1,true) and csv:find('0002.jpg,yellow,Constructive critique',1,true) and csv:find('0003.jpg,green,Constructive critique',1,true))
for i=1,3 do
    local file='previews/000'..i..'.jpg'
    assert(contents(file)==tostring(i));os.remove(path..'/'..file)
end
assert(contents('Local-index.csv'):find('test1.jpg',1,true))
assert(sdk.LrTasks.execute("/usr/bin/unzip -Z1 '"..revealed.."' | grep -q 'Local-index'")~=0)
os.remove(path..'/Local-index.csv')
os.remove(revealed);os.remove(path..'/feedback.csv');os.remove(path..'/Instructions.txt')
assert(lfs.rmdir(path..'/previews'));assert(lfs.rmdir(path..'/render'));assert(lfs.rmdir(path));assert(lfs.rmdir(root))
print('Mixed feedback ZIP, reverse render order and Finder handoff passed')
