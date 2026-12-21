local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Views=import 'LrView'
local Paths=import 'LrPathUtils'
local function modulePath(name) return Paths.child(_PLUGIN.path,name..'.lua') end
local model=dofile(modulePath('StudioModel'))

local function photoCount(n)
    return n..(n==1 and ' photo' or ' photos')
end

local function showPhotos(catalog,photos,openMap)
    local view=import 'LrApplicationView'
    if view.getCurrentModuleName()~='library' then view.switchToModule('library') end
    view.showView('grid')
    Tasks.yield()
    local others,ids={},{}
    for i,photo in ipairs(photos) do
        ids[photo.localIdentifier]=true
        if i>1 then others[#others+1]=photo end
    end
    catalog:setSelectedPhotos(photos[1],others)
    Tasks.yield()
    local function selectionMatches()
        local current=catalog:getTargetPhoto() and catalog:getTargetPhotos() or {}
        if #current~=#photos then return false end
        for _,photo in ipairs(current) do
            if not ids[photo.localIdentifier] then return false end
        end
        return true
    end
    if not selectionMatches() then
        Dialogs.message('Lightroom could not select the whole group',
            'Check the current Grid filters and any collapsed stacks, then select the shoot and reopen the dashboard.','warning')
        return
    end
    if openMap then
        view.switchToModule('map')
        Tasks.yield()
        if not selectionMatches() then
            Dialogs.message('Lightroom changed the selection in Map',
                'Check which photos are selected before assigning a location.','warning')
        end
    end
end

local function run(ctx)
    local catalog=import('LrApplication').activeCatalog()
    local active=catalog:getTargetPhoto()
    local selection=active and catalog:getTargetPhotos() or {}
    if #selection==0 then
        Dialogs.message('Shoot dashboard','Select the photos for a shoot or sub-shoot in Lightroom Grid.','info')
        return
    end
    -- Freeze membership before yielding to Lightroom for the progress display.
    local captured={}
    for i,photo in ipairs(selection) do captured[i]=photo end
    local progress=import('LrProgressScope'){title='Reading shoot selection',functionContext=ctx}
    progress:setCancelable(true)
    local shoot=model.shoot(captured,function(done)
        progress:setPortionComplete(done,#captured)
        Tasks.yield()
        return not progress:isCanceled()
    end)
    progress:done()
    if not shoot then return end

    local factory=Views.osFactory()
    local root
    local function choose(key)
        if root then Dialogs.stopModalWithResult(root,key) end
    end
    local function button(key,label,width,enabled)
        return factory:push_button{title=label,width=width,enabled=enabled,action=function() choose(key) end}
    end
    local function heading(title)
        return factory:static_text{title=title,font='<system/bold>'}
    end
    local function addGroup(section,key,label,verb)
        local n=#shoot[key]
        if n==0 then return end
        section[#section+1]=factory:row{spacing=8,
            factory:static_text{title=label,width=184},
            button(key,verb..' '..n,94,true)}
    end
    local width=602
    local yellow,missing=#shoot.yellow,#shoot.missingGPS
    local readyCount=#shoot.ready
    local readyView=readyCount>0 and yellow==0 and #shoot.develop==0 and #shoot.cull==0 and #shoot.other==0
    local nextStep,nextText
    if yellow>0 then
        nextStep='Next up: Classify '..photoCount(yellow)
        if missing>0 then
            nextText=photoCount(missing)..' without GPS in the yellow picks. Open them in Map while the location is fresh. Export is still available.'
        else
            nextText='All selected yellow picks have GPS. Export them for classification.'
        end
    elseif #shoot.develop>0 then
        nextStep='Next up: Develop '..photoCount(#shoot.develop)
        nextText='Select the picked photos below. Mark each one yellow when its edit is ready.'
    elseif #shoot.cull>0 then
        nextStep='Next up: Cull '..photoCount(#shoot.cull)
        nextText='Select the unflagged photos below. Use P to pick or X to reject in Lightroom.'
    elseif readyView then
        nextStep=photoCount(readyCount)..' ready to use'
        nextText=#shoot.review>0 and (photoCount(#shoot.review)..' with follow-up decisions.')
            or 'No outstanding review decisions in this selection.'
    elseif #shoot.other>0 then
        nextStep=photoCount(#shoot.other)..' outside the standard workflow'
        nextText='Open Other labels or flags to see the flag and label combinations.'
    elseif #shoot.review>0 then
        nextStep='Next up: Review decisions'
    end

    local actions={spacing=10,button('import','Import results',132,true)}
    if yellow>0 then table.insert(actions,1,button('export','Export '..yellow..' for classification',208,true)) end
    if missing>0 then actions[#actions+1]=button('missingGPS','Show '..missing..' without GPS',164,true) end

    local stages={spacing=6,place_vertical=0,heading('Shoot progress')}
    addGroup(stages,'cull','Still to pick or reject','Select')
    addGroup(stages,'develop','Picked · To develop','Select')
    addGroup(stages,'yellow','Yellow · Ready to classify','Select')
    addGroup(stages,'ready','Green · Ready to use','Select')
    addGroup(stages,'rejected','Rejected','Select')
    addGroup(stages,'other','Other labels or flags','Open')
    addGroup(stages,'videos','Videos (classification skips these)','Select')

    local ratings={spacing=5,
        heading('Ready photos with both ratings: '..shoot.paired),
        factory:row{spacing=10,
            factory:static_text{title='Stars',width=50},
            factory:static_text{title='Lightroom',width=66,alignment='right'},
            factory:static_text{title='AI',width=56,alignment='right'}}}
    for stars=5,1,-1 do
        if shoot.manual[stars]+shoot.ai[stars]>0 then
            ratings[#ratings+1]=factory:row{spacing=10,
                factory:static_text{title=tostring(stars),width=50},
                factory:static_text{title=tostring(shoot.manual[stars]),width=66,alignment='right'},
                factory:static_text{title=tostring(shoot.ai[stars]),width=56,alignment='right'}}
        end
    end
    local quality={spacing=6,place_vertical=0,heading('Compare ratings')}
    addGroup(quality,'largeGap','Ratings differ by 2+ stars','Inspect')
    addGroup(quality,'aiHigher','AI rated higher','Inspect')
    addGroup(quality,'manualHigher','You rated higher','Inspect')
    if shoot.paired>0 then quality[#quality+1]=factory:column(ratings) end

    local standouts={spacing=6,place_vertical=0,heading('Start with the five-star photos')}
    addGroup(standouts,'aiFive','AI five stars','Inspect')
    addGroup(standouts,'manualFive','Lightroom five stars','Inspect')
    if #shoot.candidates<readyCount then
        addGroup(standouts,'candidates','4 or 5 stars from either','Inspect')
    end
    if #standouts==1 then standouts[1]=heading('Ready photos') end
    addGroup(standouts,'ready','All ready photos','Select')

    local photoTotal=#captured-#shoot.videos
    local scope=photoCount(photoTotal)..' selected'
    if #shoot.videos>0 then scope=scope..' · '..#shoot.videos..' video'..(#shoot.videos==1 and '' or 's') end
    local flags=shoot.flags
    local flagSummary=flags[1]..' picked  ·  '..flags[0]..' unflagged  ·  '..flags[-1]..' rejected'
    if shoot.unknownFlags>0 then flagSummary=flagSummary..'  ·  '..shoot.unknownFlags..' with flag unavailable' end
    local contents={spacing=12,factory:row{spacing=12,
        factory:static_text{title=scope,font='<system/bold>',width=268},
        button('inspect','Inspect photos',138,#shoot.videos<#captured),
        button('intent','Set photographic intent…',168,#shoot.videos<#captured)}}
    if not readyView then contents[#contents+1]=factory:static_text{title=flagSummary,width=width} end
    if nextStep then contents[#contents+1]=heading(nextStep) end
    if nextText then contents[#contents+1]=factory:static_text{title=nextText,width=width,height_in_lines=readyView and 1 or 2} end
    if #shoot.review>0 then
        contents[#contents+1]=button('review','Review decisions ('..#shoot.review..')',220,true)
    end
    if not readyView then contents[#contents+1]=factory:row(actions) end
    contents[#contents+1]=factory:separator{fill_horizontal=1}
    local panels={spacing=24}
    if readyView then
        panels[#panels+1]=factory:column(standouts)
        if #quality>1 then panels[#panels+1]=factory:column(quality) end
    else
        panels[#panels+1]=factory:column(stages)
        if #standouts>2 then panels[#panels+1]=factory:column(standouts) end
    end
    contents[#contents+1]=factory:row(panels)
    if not readyView and #quality>1 then contents[#contents+1]=factory:column(quality) end
    if readyView then
        local extras={spacing=10,button('import','Import results',132,true)}
        if #shoot.rejected>0 then extras[#extras+1]=button('rejected','Select rejected ('..#shoot.rejected..')',154,true) end
        if #shoot.videos>0 then extras[#extras+1]=button('videos','Select videos ('..#shoot.videos..')',134,true) end
        contents[#contents+1]=factory:separator{fill_horizontal=1}
        contents[#contents+1]=factory:row(extras)
    end
    root=factory:column(contents)
    local choice=Dialogs.presentModalDialog{title='Shoot dashboard',contents=root,actionVerb='Close',cancelVerb='< exclude >'}
    root=nil
    if choice=='export' and yellow>0 then
        assert(loadfile(modulePath('ExportBatch')))(shoot.yellow)
    elseif choice=='inspect' then
        dofile(modulePath('PhotoAssessment')).show(captured,active)
    elseif choice=='intent' then
        dofile(modulePath('PhotographicIntentDialog')).show(captured)
    elseif choice=='import' then
        dofile(modulePath('ResultImport')).run(true,captured)
    elseif choice=='review' and #shoot.review>0 then
        assert(loadfile(modulePath('VisualReview')))(shoot.review)
    elseif choice=='other' and #shoot.other>0 then
        local details={}
        for description,n in pairs(shoot.otherDetails) do
            details[#details+1]=photoCount(n)..' · '..description
        end
        table.sort(details)
        if Dialogs.confirm('Other labels or flags',table.concat(details,'\n'),'Select in Grid','Close')=='ok' then
            showPhotos(catalog,shoot.other)
        end
    elseif shoot[choice] and type(shoot[choice])=='table' and #shoot[choice]>0 then
        local titles={aiFive='AI five stars',manualFive='Lightroom five stars',candidates='4 or 5 stars from either',
            largeGap='Ratings differ by 2+ stars',aiHigher='AI rated higher',manualHigher='You rated higher'}
        if titles[choice] then
            local photos=shoot[choice]
            dofile(modulePath('PhotoAssessment')).show(photos,photos[1],titles[choice])
        else
            showPhotos(catalog,shoot[choice],choice=='missingGPS')
        end
    end
end

Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        import('LrFunctionContext').callWithContext('Shoot dashboard',run)
    end)
    if not ok then Dialogs.message('Dashboard unavailable',tostring(err),'critical') end
end)
