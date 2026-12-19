_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={}
function import(name) return sdk[name] end
local realDo=dofile
local function noop() end
sdk.LrPathUtils={child=function(a,b) return a..'/'..b end}
sdk.LrTasks={startAsyncTask=function(fn) fn() end,pcall=pcall,yield=noop}
sdk.LrFunctionContext={callWithContext=function(_,fn) fn({}) end}
sdk.LrProgressScope=function()
    return {setCancelable=noop,setPortionComplete=noop,done=noop,isCanceled=function() return false end}
end
sdk.LrBinding={makePropertyTable=function()
    local state,observers={},{}
    function state:addObserver(key,fn) observers[key]=fn end
    return setmetatable({},{__index=state,__newindex=function(_,key,value)
        state[key]=value
        if observers[key] then observers[key]() end
    end})
end}
sdk.LrView={bind=function(key) return key end,osFactory=function()
    return setmetatable({},{__index=function(_,kind)
        return function(_,items)
            local node={kind=kind,children={}}
            for key,value in pairs(items) do
                if type(key)=='number' then node.children[key]=value else node[key]=value end
            end
            return node
        end
    end})
end}
local dialog,stopped,notice
sdk.LrDialogs={
    message=function(title,details,kind)
        assert(kind~='critical',details)
        notice=title
    end,
    stopModalWithResult=function(root,result)
        assert(root==dialog and not stopped)
        stopped=result
    end}
local function find(node,check)
    if check(node) then return node end
    for _,child in ipairs(node.children) do
        local match=find(child,check)
        if match then return match end
    end
end
local function title(node,name)
    return assert(find(node,function(view) return view.title==name end),name)
end
local function photo(id,rating,ai)
    local raw={rating=rating,pickStatus=1,colorNameForLabel='green',dateTimeOriginalISO8601='2026-10-02T12:04:06'}
    local formatted={fileName='Photo-'..id..'.cr3',cameraModel='Camera',lens='Telephoto',
        title='Bird on a branch',isoSpeedRating='ISO 320',city='Locality'}
    local properties={aiRating=ai}
    return {localIdentifier=id,raw=raw,props=properties,
        getRawMetadata=function(_,key) return raw[key] end,
        getFormattedMetadata=function(_,key) return formatted[key] end,
        getPropertyForPlugin=function(_,_,key) return properties[key] end}
end
local list={}
for i=1,12 do list[i]=photo(i,0,nil) end
local paired=list[10]
paired.raw.rating=3
paired.props.aiRating='4'
paired.props.aiScore='76.0'
paired.props.aiComposition='8'
paired.props.aiFocus='7'
paired.props.aiExposure='8'
paired.props.aiImpact='8'
paired.props.aiCleanliness='6'
paired.props.aiRationale='The wings and open sky balance the frame.'
paired.props.editingGuidance='Lift the shadows slightly.'
local video=photo(99,0,nil)
video.raw.isVideo=true
table.insert(list,1,video)
local inspector=realDo(_PLUGIN.path..'/PhotoAssessment.lua')
local count,edited=0,nil
function dofile(path)
    if path:match('/PhotographicIntentDialog%.lua$') then return {show=function(photos,after)
        assert(#photos==1 and not dialog and type(after)=='function'); edited=photos[1]
    end} end
    return realDo(path)
end
local function visiblePhoto(root,expected)
    local props=root.bind_to_object
    local preview=assert(find(root,function(node)
        return node.kind=='catalog_photo' and props[node.visible]
    end))
    assert(preview.photo.localIdentifier==expected)
    assert(props.current:find('Photo-'..expected..'.cr3',1,true))
    return props
end
sdk.LrDialogs.presentModalDialog=function(args)
    count=count+1
    dialog=args.contents;stopped=nil
    assert(args.title=='Photo assessment')
    if count==1 then
        local props=visiblePhoto(dialog,10)
        assert(props.ratings=='Lightroom: 3/5   ·   AI: 4/5 · 76.0/100')
        assert(props.details:find('Composition 8/10 · Focus 7/10 · Exposure 8/10 · Impact 8/10 · Cleanliness 6/10',1,true))
        assert(props.details:find('The wings and open sky balance the frame.',1,true))
        assert(props.details:find('Lift the shadows slightly.',1,true))
        assert(props.details:find('Bird on a branch\n2026-10-02 12:04:06\nCamera · Telephoto\nISO 320\nLocality',1,true))
        assert(title(dialog,'ratings').kind=='static_text' and title(dialog,'details').kind=='static_text')
        title(dialog,'Previous').action()
        visiblePhoto(dialog,9)
        assert(props.ratings=='Lightroom: Unrated   ·   AI: Unassessed')
        assert(not props.details:find('Lift the shadows slightly.',1,true))
        title(dialog,'Next').action()
        visiblePhoto(dialog,10)
        assert(props.details:find('Lift the shadows slightly.',1,true))
        title(dialog,'Next').action()
        assert(stopped=='continue')
    else
        local props=visiblePhoto(dialog,11)
        assert(props.ratings=='Lightroom: Unrated   ·   AI: Unassessed')
        assert(props.details:find('No assessment rationale available.',1,true))
        title(dialog,'Next').action()
        visiblePhoto(dialog,12)
        assert(not dialog.bind_to_object.following)
        title(dialog,'Set photographic intent…').action()
    end
    dialog=nil
    return stopped or 'ok'
end
inspector.show(list,paired)
assert(count==2 and edited.localIdentifier==12)
dofile=realDo
inspector.show({video},video)
assert(count==2 and notice=='Photo assessment')

local function kw(name,parent)
    return {getName=function() return name end,getParent=function() return parent end}
end
local projects=kw('~Project',kw('~PHOTOGRAPHY'))
local river=kw('River',projects)
local coast=kw('Coast',projects)
local town=kw('Town',projects)
local both=photo(22,3,'4')
local manual=photo(23,4,nil)
local below=photo(24,3,'3')
local notReady=photo(25,5,'5')
local coastOnly=photo(26,5,nil)
local townOnly=photo(27,2,'3')
both.raw.keywords={river,kw('Chapter',river),coast}
manual.raw.keywords={river}
below.raw.keywords={river}
notReady.raw.keywords={river}
notReady.raw.colorNameForLabel='yellow'
coastOnly.raw.keywords={coast}
townOnly.raw.keywords={town}
local rejected=photo(28,5,'5')
rejected.raw.pickStatus=-1
local clip=photo(29,5,'5')
clip.raw.isVideo=true
local five=photo(30,2,'5')
local undated=photo(31,nil,'3')
five.raw.dateTimeOriginalISO8601='2026-08-02T10:00:00'
manual.raw.dateTimeOriginalISO8601='2024-01-10T00:00:00'
below.raw.dateTimeOriginalISO8601='2025-07-01T00:00:00'
undated.raw.dateTimeOriginalISO8601=nil
local catalogue={both,manual,below,notReady,coastOnly,townOnly,rejected,clip,five,undated}
local rawCalls,assessmentCalls=0,0
local function readBatch(photos,fields,source)
    local result={}
    for _,p in ipairs(photos) do
        local row={}
        for _,field in ipairs(fields) do row[field]=p[source][field] end
        result[p]=row
    end
    return result
end
for _,p in ipairs(catalogue) do
    p.getRawMetadata=function() error('Portfolio should batch raw metadata') end
    p.getPropertyForPlugin=function() error('Portfolio should batch AI ratings') end
end
sdk.LrApplication={activeCatalog=function() return {
    getAllPhotos=function() return catalogue end,
    batchGetRawMetadata=function(_,photos,fields)
        rawCalls=rawCalls+1
        assert(#photos==(rawCalls==1 and 10 or 7))
        return readBatch(photos,fields,'raw')
    end,
    batchGetPropertyForPlugin=function(_,photos,plugin,fields)
        assessmentCalls=assessmentCalls+1
        assert(#photos==7 and plugin==_PLUGIN and #fields==1 and fields[1]=='aiRating')
        return readBatch(photos,fields,'props')
    end,
    setSelectedPhotos=function() error('Portfolio inspector changed Lightroom selection') end,
} end}
local opened
function dofile(path)
    if path:match('/PhotoAssessment%.lua$') then return {show=function(photos,active,label)
        assert(not dialog and not active)
        opened={photos=photos,title=label}
    end} end
    return realDo(path)
end
local graphChecked=false
sdk.LrDialogs.presentModalDialog=function(args)
    if args.title=='AI five-star trend' then
        local rows=args.contents.children[4].children[1].children
        assert(#rows==3)
        local expected={{'2024','—','No AI assessments'},
            {'2025','0.0%','0 of 1'},{'2026','33.3%','1 of 3'}}
        for i,row in ipairs(rows) do
            assert(row.children[1].title==expected[i][1])
            assert(row.children[3].title==expected[i][2])
            assert(row.children[4].title==expected[i][3])
            assert((row.children[2].title~='')==(i==3))
        end
        graphChecked=true
        return 'ok'
    end
    assert(args.title=='Portfolio dashboard')
    dialog=args.contents;stopped=nil
    local props=dialog.bind_to_object
    assert(props.candidateTitle=='Open 4 candidates')
    if not graphChecked then
        title(dialog,'AI five-star trend…').action()
        return stopped
    end
    local scopes={}
    for _,item in ipairs(dialog.children[1].items) do scopes[item.title]=item.value end
    props.scope=assert(scopes['Project  /  Town'])
    assert(not props.hasCandidates)
    title(dialog,'candidateTitle').action()
    assert(not stopped)
    props.scope=assert(scopes['Project  /  River'])
    assert(props.candidateTitle=='Open 2 candidates')
    title(dialog,'candidateTitle').action()
    dialog=nil
    return stopped
end
realDo(_PLUGIN.path..'/PortfolioDashboard.lua')
dofile=realDo
assert(rawCalls==2 and assessmentCalls==1 and graphChecked)
assert(opened.title=='Portfolio candidates · Project  /  River')
assert(#opened.photos==2 and opened.photos[1]==both and opened.photos[2]==manual)
print('Photo assessment navigation, unrated photos and project candidate filters passed')
