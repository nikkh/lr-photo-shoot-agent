local M={}
local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Paths=import 'LrPathUtils'
local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
local intent=dofile(Paths.child(_PLUGIN.path,'Intent.lua'))

local function text(value)
    if value==nil then return '' end
    local result=tostring(value)
    return result:match('%S') and result or ''
end

local function joined(separator,...)
    local values={}
    for index=1,select('#',...) do
        local value=text(select(index,...))
        if value~='' then values[#values+1]=value end
    end
    return table.concat(values,separator)
end

local function rating(value,fallback)
    local number=tonumber(value)
    if number and number>=1 and number<=5 and number==math.floor(number) then return number..'/5' end
    return fallback
end

local function describe(photo)
    local function formatted(key) return text(photo:getFormattedMetadata(key)) end
    local a=assessment.read(photo,true)
    local iso=formatted('isoSpeedRating'):gsub('^%s*[Ii][Ss][Oo]%s*','')
    if iso~='' then iso='ISO '..iso end
    local date=text(photo:getRawMetadata('dateTimeOriginalISO8601')):sub(1,19):gsub('T',' ')
    local place=joined(', ',formatted('location'),formatted('city'),formatted('stateProvince'),formatted('country'))
    local camera=joined(' · ',formatted('cameraModel'),formatted('lens'))
    local exposure=joined(' · ',formatted('focalLength'),formatted('exposure'),iso)
    local keys={}
    for _,keyword in ipairs(photo:getRawMetadata('keywords') or {}) do
        if keyword:getAttributes().keywordType~='person' then
            keys[#keys+1]=keyword:getName()
        end
    end
    table.sort(keys)
    local lines={}
    for _,field in ipairs({
        {'Composition',a.aiComposition},{'Focus',a.aiFocus},{'Exposure',a.aiExposure},
        {'Impact',a.aiImpact},{'Cleanliness',a.aiCleanliness},
    }) do
        local score=tonumber(field[2])
        if score and score>=0 and score<=10 then
            lines[#lines+1]=field[1]..' '..score..'/10'
        end
    end
    local ai=rating(a.aiRating,'Unassessed')
    local score=tonumber(a.aiScore)
    if ai~='Unassessed' and score and score>=0 and score<=100 then
        ai=ai..' · '..string.format('%.1f',score)..'/100'
    end

    local metadata=joined('\n',formatted('title'),formatted('caption'),date,camera,exposure,place)
    local direction=intent.read(photo)
    local intentLabel=direction.photographicIntent~='' and direction.photographicIntent or 'Undetermined'
    if direction.photographicIntentSource~='' then
        intentLabel=intentLabel..' ('..direction.photographicIntentSource..')'
    end
    local keywords=table.concat(keys,', ')
    local summary=joined('\n',metadata,keywords~='' and ('Keywords: '..keywords) or '')
    return {
        name=formatted('fileName'),
        ratings='Lightroom: '..rating(photo:getRawMetadata('rating'),'Unrated')..'   ·   AI: '..ai,
        intent='Photographic intent: '..intentLabel,
        scores=table.concat(lines,' · '),
        rationale=text(a.aiRationale),
        guidance=text(a.editingGuidance),
        metadata=summary~='' and summary or 'No additional metadata available.',
    }
end

local function inspection(ctx,photos,index,title)
    local factory=Views.osFactory()
    local props=import('LrBinding').makePropertyTable(ctx)
    local bind=Views.bind
    local block=10
    local first=math.floor((index-1)/block)*block+1
    local last=math.min(first+block-1,#photos)
    local previews={place='overlapping'}
    local descriptions={}
    local root,nextIndex
    local detailLines=1
    local function detailText(data)
        return joined('\n\n',data.scores,
            'AI assessment\n'..(data.rationale~='' and data.rationale or 'No assessment rationale available.'),
            'Editing guidance\n'..(data.guidance~='' and data.guidance or 'No editing guidance available.'),
            'Photo metadata\n'..data.metadata)
    end
    for i=first,last do
        local photo=photos[i]
        local data=describe(photo)
        data.details=detailText(data)
        local lines=0
        for line in (data.details..'\n'):gmatch('(.-)\n') do
            lines=lines+math.max(1,math.ceil(#line/40))
        end
        detailLines=math.max(detailLines,lines)
        descriptions[i]=data
        props['photo'..i]=i==index
        previews[#previews+1]=factory:catalog_photo{photo=photo,width=480,height=340,visible=bind('photo'..i)}
    end
    local function display()
        local data=descriptions[index]
        props.current='Photo '..index..' of '..#photos..'  ·  '..data.name
        props.ratings=data.ratings
        props.intent=data.intent
        props.details=data.details
        props.previous=index>1
        props.following=index<#photos
    end
    local function move(offset)
        local target=index+offset
        if not root or nextIndex or target<1 or target>#photos then return end
        if target<first or target>last then
            nextIndex=target
            Dialogs.stopModalWithResult(root,'continue')
        else
            props['photo'..index]=false
            index=target
            props['photo'..index]=true
            display()
        end
    end
    display()
    root=factory:column{bind_to_object=props,spacing=10,
        factory:static_text{title=bind('current'),font='<system/bold>',width=886},
        factory:row{spacing=16,
            factory:view(previews),
            factory:scrolled_view{width=390,height=340,horizontal_scroller=false,
                factory:column{spacing=6,
                    factory:static_text{title=bind('ratings'),font='<system/bold>',width=348},
                    factory:static_text{title=bind('intent'),width=348,height_in_lines=2},
                    factory:static_text{title=bind('details'),width=348,height_in_lines=detailLines}}}},
        factory:row{spacing=10,
            factory:push_button{title='Previous',width=90,enabled=bind('previous'),action=function() move(-1) end},
            factory:push_button{title='Next',width=90,enabled=bind('following'),action=function() move(1) end},
            factory:push_button{title='Set photographic intent…',width=184,action=function()
                if root and not nextIndex then Dialogs.stopModalWithResult(root,'intent') end
            end}}}
    local result=Dialogs.presentModalDialog{title=title,contents=root,actionVerb='Close',cancelVerb='< exclude >'}
    root=nil
    return nextIndex,result=='intent' and photos[index] or nil
end

function M.show(photos,active,title)
    local stills,index={},1
    for _,photo in ipairs(photos) do
        if photo:getRawMetadata('isVideo')~=true then
            stills[#stills+1]=photo
            if active and photo.localIdentifier==active.localIdentifier then index=#stills end
        end
    end
    title=title or 'Photo assessment'
    if #stills==0 then
        Dialogs.message(title,'Select a photograph to inspect its assessment.','info')
        return
    end
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            local contexts=import 'LrFunctionContext'
            local editPhoto
            while index do
                contexts.callWithContext('Photo assessment',function(ctx)
                    index,editPhoto=inspection(ctx,stills,index,title)
                end)
            end
            if editPhoto then
                dofile(Paths.child(_PLUGIN.path,'PhotographicIntentDialog.lua')).show({editPhoto},function()
                    M.show(stills,editPhoto,title)
                end)
            end
        end)
        if not ok then Dialogs.message('Photo assessment unavailable',tostring(err),'critical') end
    end)
end

return M
