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
    local function row(key,label)
        local n=#shoot[key]
        return factory:row{spacing=8,
            factory:static_text{title=label,width=210},
            button(key,tostring(n),54,n>0)}
    end
    local width=600
    local nextStep,nextText
    local yellow,missing=#shoot.yellow,#shoot.missingGPS
    if yellow>0 then
        nextStep='Next up: Classify '..photoCount(yellow)
        if missing>0 then
            nextText=photoCount(missing)..' without GPS in the yellow picks. Open them in Map while the location is fresh. Export is still available.'
        else
            nextText='All selected yellow picks have GPS. Export them for classification.'
        end
    elseif #shoot.develop>0 then
        nextStep='Next up: Develop '..photoCount(#shoot.develop)
        nextText='Open the picked photos below. Mark each one yellow when its edit is ready.'
    elseif #shoot.cull>0 then
        nextStep='Next up: Cull '..photoCount(#shoot.cull)
        nextText='Open the unflagged photos below. Use P to pick or X to reject in Lightroom.'
    elseif #shoot.review>0 then
        nextStep='Next up: Review decisions'
        nextText='Open the follow-up decisions below. Green picks are already ready to use.'
    elseif #shoot.ready>0 then
        nextStep=photoCount(#shoot.ready)..' ready to use'
        nextText='Open the green picks below or inspect the rating comparisons.'
    elseif #shoot.other>0 then
        nextStep=photoCount(#shoot.other)..' outside the standard workflow'
        nextText='Open Other labels or flags to see the flag and label combinations.'
    else
        nextStep='Shoot progress'
        nextText='Select a different set in Grid to work on another part of the shoot.'
    end
    local actions={spacing=10,
        button('export','Export '..yellow..' for classification',208,yellow>0),
        button('import','Import results',132,true)}
    if missing>0 then
        actions[#actions+1]=button('missingGPS','Show '..missing..' without GPS',164,true)
    end

    local stages={spacing=6,place_vertical=0,
        factory:static_text{title='Shoot progress',font='<system/bold>'},
        row('cull','Still to pick or reject'),
        row('develop','Picked · To develop'),
        row('yellow','Yellow · Ready to classify'),
        row('ready','Green · Ready to use'),
        row('rejected','Rejected'),
        row('other','Other labels or flags')}
    if #shoot.videos>0 then stages[#stages+1]=row('videos','Videos (classification skips these)') end

    local ratings={spacing=5,
        factory:static_text{title='Ready photos with both ratings: '..shoot.paired,font='<system/bold>'},
        factory:row{spacing=10,
            factory:static_text{title='Stars',width=50},
            factory:static_text{title='Lightroom',width=66,alignment='right'},
            factory:static_text{title='AI',width=56,alignment='right'}}}
    for stars=5,1,-1 do
        ratings[#ratings+1]=factory:row{spacing=10,
            factory:static_text{title=tostring(stars),width=50},
            factory:static_text{title=tostring(shoot.manual[stars]),width=66,alignment='right'},
            factory:static_text{title=tostring(shoot.ai[stars]),width=56,alignment='right'}}
    end

    local photoTotal=#captured-#shoot.videos
    local scope=photoCount(photoTotal)..' selected'
    if #shoot.videos>0 then scope=scope..' · '..#shoot.videos..' video'..(#shoot.videos==1 and '' or 's') end
    local flags=shoot.flags
    local flagSummary=flags[1]..' picked  ·  '..flags[0]..' unflagged  ·  '..flags[-1]..' rejected'
    if shoot.unknownFlags>0 then flagSummary=flagSummary..'  ·  '..shoot.unknownFlags..' with flag unavailable' end
    root=factory:column{spacing=12,
        factory:row{spacing=12,
            factory:static_text{title=scope,font='<system/bold>',width=268},
            button('inspect','Inspect photos',138,#shoot.videos<#captured),
            button('intent','Set photographic intent…',168,#shoot.videos<#captured)},
        factory:static_text{title=flagSummary,width=width},
        factory:static_text{title=nextStep,font='<system/bold>'},
        factory:static_text{title=nextText,width=width,height_in_lines=2},
        factory:row(actions),
        factory:separator{fill_horizontal=1},
        factory:row{spacing=28,
            factory:column(stages),
            factory:column{spacing=6,place_vertical=0,
                factory:static_text{title='Photographs worth a second look',font='<system/bold>'},
                row('review','Follow-up decisions'),
                row('aiHigher','AI rated higher'),
                row('manualHigher','You rated higher'),
                row('candidates','Possible portfolio candidates'),
                factory:spacer{height=6},
                factory:column(ratings)}},
        factory:separator{fill_horizontal=1},
        factory:static_text{title='Flags and workflow stages are counted separately. Choose a count to work on that group.',width=width,height_in_lines=2}}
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
        showPhotos(catalog,shoot[choice],choice=='missingGPS')
    end
end

Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        import('LrFunctionContext').callWithContext('Shoot dashboard',run)
    end)
    if not ok then Dialogs.message('Dashboard unavailable',tostring(err),'critical') end
end)
