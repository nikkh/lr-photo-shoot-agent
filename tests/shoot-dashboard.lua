_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={}
function import(name) return sdk[name] end
sdk.LrPathUtils={child=function(a,b) return a..'/'..b end}
local model=dofile(_PLUGIN.path..'/StudioModel.lua')
local review=dofile(_PLUGIN.path..'/ReviewIssues.lua')
local function photo(id,pick,label,rating,ai,gps)
    local raw={pickStatus=pick,colorNameForLabel=label,rating=rating,gps=gps}
    local props={aiRating=ai}
    return {localIdentifier=id,raw=raw,props=props,
        getRawMetadata=function(_,key) return raw[key] end,
        getFormattedMetadata=function(_,key) if key=='label' then return raw.label end end,
        getPropertyForPlugin=function(_,_,key) return props[key] end,
        setPropertyForPlugin=function(_,_,key,value) props[key]=value end}
end
local cull=photo(1,0,'none')
local develop=photo(2,1,'none')
local yellow=photo(3,1,'yellow',nil,nil,{latitude=0,longitude=0})
local missing=photo(4,1,'yellow',nil,nil,{latitude=52})
local aiHigher=photo(5,1,'green',2,'4')
local manualHigher=photo(6,1,'green',5,'3')
local unrated=photo(7,1,'green',0,'5')
local rejected=photo(8,-1,'yellow',5,'5')
local red=photo(9,1,'red')
local custom=photo(10,1,'gray')
custom.raw.label='Internal'
local video=photo(11,1,'yellow')
video.raw.isVideo=true
local otherShoot=photo(12,1,'yellow')
local function issue(status)
    return {key='species-check',category='Identification',reason='Confirm species',proposed='Bird',status=status}
end
review.write(aiHigher,{issue('Open')})
review.write(rejected,{issue('Open')})
review.write(manualHigher,{issue('Confirmed')})
local full={cull,develop,yellow,missing,aiHigher,manualHigher,unrated,rejected,red,custom,video}
local function same(photos,...)
    local expected={...}
    assert(#photos==#expected,'Unexpected group size')
    for i,p in ipairs(photos) do assert(p==expected[i],'Unexpected photo in group') end
end
local s=model.shoot(full)
same(s.cull,cull)
same(s.develop,develop)
same(s.yellow,yellow,missing)
same(s.missingGPS,missing)
same(s.ready,aiHigher,manualHigher,unrated)
same(s.review,aiHigher)
same(s.aiHigher,aiHigher)
same(s.aiFive,unrated)
same(s.manualFive,manualHigher)
same(s.largeGap,aiHigher,manualHigher)
same(s.manualHigher,manualHigher)
same(s.candidates,aiHigher,manualHigher,unrated)
same(s.rejected,rejected,red)
same(s.videos,video)
same(s.other,custom)
assert(s.flags[1]==8 and s.flags[0]==1 and s.flags[-1]==1)
assert(s.otherDetails['Picked · Label: Internal · Colour: gray']==1)
local emptyLabel=photo(13,1,'white')
emptyLabel.getRawMetadata=function(_,key) assert(key~='label');return emptyLabel.raw[key] end
local otherLabels=model.shoot({emptyLabel,custom})
same(otherLabels.develop,emptyLabel)
same(otherLabels.other,custom)
assert(otherLabels.flags[1]==2)
local greyPicks={}
for i=1,44 do
    local grey=photo(i+100,1,i%2==0 and 'grey' or 'gray')
    if i%3==0 then
        grey.getFormattedMetadata=function() return false end
    else
        grey.getFormattedMetadata=function() error('No formatted label available') end
    end
    greyPicks[#greyPicks+1]=grey
end
local unlabelled=model.shoot(greyPicks)
assert(unlabelled.flags[1]==44 and #unlabelled.develop==44 and #unlabelled.other==0)
local white=photo(300,1,'white')
white.getFormattedMetadata=function() error('No formatted label available') end
same(model.shoot({white}).other,white)

assert(s.paired==2 and s.manual[2]==1 and s.manual[5]==1 and s.ai[4]==1 and s.ai[3]==1 and s.ai[5]==0)
assert(not model.shoot(full,function() return false end))
same(model.shoot({otherShoot}).missingGPS,otherShoot)

local current,command,commandPhotos,stopped,modal,grid,notice
local rejectGrid,dropMapSelection,map
local catalog={
    getTargetPhoto=function() return current[1] end,
    getTargetPhotos=function() return #current>0 and current or full end,
    getAllPhotos=function() error('Dashboard must not query the entire catalogue') end,
    setSelectedPhotos=function(_,active,others)
        assert(not modal,'Grid selection changed while modal was open')
        if rejectGrid then current={otherShoot};return end
        current={active}
        for _,photo in ipairs(others) do current[#current+1]=photo end
    end}
local function noop() end
sdk.LrApplication={activeCatalog=function() return catalog end}
sdk.LrApplicationView={
    getCurrentModuleName=function() return 'library' end,
    showView=function(view) assert(view=='grid');grid=true end,
    switchToModule=function(module)
        assert(module=='map' and grid and not modal)
        same(current,missing)
        map=true
        if dropMapSelection then current={} end
    end}
sdk.LrTasks={startAsyncTask=function(fn) fn() end,pcall=pcall,yield=noop}
sdk.LrFunctionContext={callWithContext=function(_,fn) fn({}) end}
sdk.LrProgressScope=function()
    return {setCancelable=noop,setPortionComplete=noop,done=noop,isCanceled=function() return false end}
end
sdk.LrView={osFactory=function()
    return setmetatable({},{__index=function(_,kind)
        return function(_,items)
            -- Lightroom builds the view from the children present at this call.
            local node={kind=kind,children={}}
            for key,value in pairs(items) do
                if type(key)=='number' then node.children[key]=value else node[key]=value end
            end
            return node
        end
    end})
end}
local function locate(node,match)
    if match(node) then return node end
    for _,child in ipairs(node.children) do
        local found=locate(child,match)
        if found then return found end
    end
end
sdk.LrDialogs={
    message=function(title,details,kind)
        assert(kind~='critical',details)
        notice=title
    end,
    stopModalWithResult=function(node,key)
        assert(node==modal and not stopped)
        stopped=key
    end}
local realLoad,realDo=loadfile,dofile
function loadfile(path)
    local action=path:match('/ExportBatch%.lua$') and 'export' or path:match('/VisualReview%.lua$') and 'review'
    if action then return function(photos)
        assert(not modal)
        command,commandPhotos=action,photos
    end end
    return realLoad(path)
end
function dofile(path)
    if path:match('/PhotoAssessment%.lua$') then
        return {show=function(photos,active)
            assert(not modal and active==photos[1])
            command,commandPhotos='inspect',photos
        end}
    end
    if path:match('/PhotographicIntentDialog%.lua$') then
        return {show=function(photos)
            assert(not modal)
            command,commandPhotos='intent',photos
        end}
    end
    if path:match('/ResultImport%.lua$') then
        return {run=function(apply,photos)
            assert(apply and not modal)
            command,commandPhotos='import',photos
        end}
    end
    return realDo(path)
end
local function open(selection,title,button,afterOpen)
    current=selection
    command,commandPhotos,stopped,grid,notice,map=nil,nil,nil,nil,nil,nil
    sdk.LrDialogs.presentModalDialog=function(dialog)
        assert(dialog.title=='Shoot dashboard' and #selection>0)
        modal=dialog.contents
        assert(locate(modal,function(item) return item.title==title end))
        local counts=locate(modal,function(item)
            return item.kind=='column' and item.children[1].title=='Ready photos with both ratings: 2'
        end)
        if selection==full then
            assert(counts and #counts.children==6,'Only occupied rating rows should appear')
            local expected={{'5','1','0'},{'4','0','1'},{'3','0','1'},{'2','1','0'}}
            for i,values in ipairs(expected) do
                for j,value in ipairs(values) do assert(counts.children[i+2].children[j].title==value) end
            end
        end
        if afterOpen then afterOpen() end
        if button then
            local control
            if button=='AI rated higher' or button=='Videos (classification skips these)' or button=='Other labels or flags' then
                local row=locate(modal,function(item) return item.kind=='row' and item.children[1].title==button end)
                control=row.children[2]
            else
                control=locate(modal,function(item) return item.title==button and item.kind=='push_button' end)
            end
            assert(control and control.enabled)
            control.action()
        end
        modal=nil
        return stopped or 'cancel'
    end
    realDo(_PLUGIN.path..'/ShootDashboard.lua')
end
open({},nil,nil)
assert(not command and notice=='Shoot dashboard')
open(full,'10 photos selected · 1 video','Export 2 for classification',function() current={otherShoot} end)
assert(command=='export')
same(commandPhotos,yellow,missing)
same(current,otherShoot)
open({develop,unrated},'2 photos selected','Inspect photos',function() current={otherShoot} end)
assert(command=='inspect')
same(commandPhotos,develop,unrated)
same(current,otherShoot)
open({develop,unrated},'2 photos selected','Set photographic intent…',function() current={otherShoot} end)
assert(command=='intent')
same(commandPhotos,develop,unrated)
same(current,otherShoot)
open(full,'10 photos selected · 1 video','Import results',function() current={otherShoot} end)
assert(command=='import')
same(commandPhotos,cull,develop,yellow,missing,aiHigher,manualHigher,unrated,rejected,red,custom,video)
open(full,'10 photos selected · 1 video','Review decisions (1)',function() current={otherShoot} end)
assert(command=='review')
same(commandPhotos,aiHigher)
open(full,'10 photos selected · 1 video','Videos (classification skips these)')
assert(grid and not command)
same(current,video)
sdk.LrDialogs.confirm=function(title,info,verb)
    assert(title=='Other labels or flags' and verb=='Select in Grid')
    assert(info:find('1 photo · Picked · Label: Internal · Colour: gray',1,true))
    return 'ok'
end
open({custom},'1 picked  ·  0 unflagged  ·  0 rejected','Other labels or flags')
assert(grid and not command)
same(current,custom)
open({yellow,missing},'2 photos selected','Show 1 without GPS')
assert(grid and map and not command and not notice)
same(current,missing)
dropMapSelection=true
open({yellow,missing},'2 photos selected','Show 1 without GPS')
assert(grid and map and notice=='Lightroom changed the selection in Map')
dropMapSelection=false
open({aiHigher,manualHigher},'2 photos selected','AI rated higher')
assert(not grid and not map and command=='inspect')
same(commandPhotos,aiHigher)
rejectGrid=true
open({yellow,missing},'2 photos selected','Show 1 without GPS')
assert(grid and not map and notice=='Lightroom could not select the whole group' and not command)
rejectGrid=false
open({yellow},'1 photo selected','Export 1 for classification')
assert(command=='export')
same(commandPhotos,yellow)
local macro={}
for i=1,18 do
    local rating=i<=5 and 5 or i<=14 and 4 or 3
    local ai=i==14 or i>=17
    macro[i]=photo(400+i,1,'green',rating,ai and '4' or '5')
end
open(macro,'18 photos ready to use','Inspect 15',function()
    assert(locate(modal,function(n) return n.title=='AI five stars' end))
    assert(locate(modal,function(n) return n.title=='Lightroom five stars' end))
    assert(locate(modal,function(n) return n.title=='AI rated higher' end).kind=='static_text')
    local comparisons=locate(modal,function(n) return n.kind=='row' and n.children[1].title=='AI rated higher' end)
    assert(comparisons.children[2].title=='Inspect 12')
    assert(not locate(modal,function(n) return n.title=='4 or 5 stars from either' or n.title=='Shoot progress'
        or n.title=='Export 0 for classification' end))
end)
assert(command=='inspect' and #commandPhotos==15)
same(current,unpack(macro))
loadfile,dofile=realLoad,realDo
print('Shoot dashboard workflow, scope, GPS, ratings and action routing passed')
