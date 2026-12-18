local T=import 'LrTasks'
local V=import 'LrView'
local D=import 'LrDialogs'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local function run(ctx)
    local cat=import('LrApplication').activeCatalog()
    local model,issues,review=mod('StudioModel'),mod('ReviewIssues'),mod('Review')
    local selected=cat:getTargetPhoto() and cat:getTargetPhotos() or {}
    local groups=model.group(selected,issues)
    if #groups==0 then
        if D.confirm('No open decisions in this selection','Open the outstanding review collection and select the photographs you want to compare.','Open queue','Cancel')=='ok' then review.run('queue') end
        return
    end
    local props=import('LrBinding').makePropertyTable(ctx)
    local f=V.osFactory()
    local bind=V.bind
    local items={}
    for i,g in ipairs(groups) do
        local summary=(g.issue.reason or ''):gsub('[%c]',' ')
        if #summary>62 then
            local n=62
            while n>0 and summary:byte(n+1)>=128 and summary:byte(n+1)<192 do n=n-1 end
            summary=summary:sub(1,n)..'…'
        end
        items[i]={title=i..'  ·  '..#g.items..'  ·  '..g.issue.category..'  ·  '..summary,value=i}
    end
    local pos,page=1,1
    props.group=1
    local function current()return groups[props.group] end
    local refreshing=false
    local function recount()
        local n=0
        for _,item in ipairs(current().items) do if item.checked then n=n+1 end end
        props.total=n..' marked in this group'
    end
    local function refresh()
        refreshing=true
        local g=current()
        local p=g.items[pos].photo
        local function fmt(k) return p:getFormattedMetadata(k) or '' end
        local function prop(k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
        props.photo=p
        props.counter='Photo '..pos..' of '..#g.items..'    •    '..fmt('fileName')
        props.info=fmt('cameraModel')..'   '..fmt('lens')..'\n'..fmt('focalLength')..'   '..fmt('exposure')..'   ISO '..fmt('isoSpeedRating')
        local keys={}
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
            if k:getAttributes().keywordType~='person' then keys[#keys+1]=k:getName() end
        end
        table.sort(keys)
        local gps=p:getRawMetadata('gps')
        local coord=gps and string.format('%.5f, %.5f',gps.latitude,gps.longitude) or 'No GPS'
        props.metadata=(p:getRawMetadata('dateTimeOriginalISO8601') or ''):sub(1,10)..'   '..fmt('title')..'\n'..coord..'   '..prop('gpsStatus')..'\n'..table.concat(keys,', ')
        local r=g.issue
        props.reason=r.reason
        props.change=(r.incorrect~='' and 'Flagged keyword — '..r.incorrect or 'No keyword removal proposed')..'\n'..
            (r.proposed~='' and 'Suggested — '..r.proposed or 'No automatic replacement. Check the current metadata.')..
            (g.count>1 and '\n'..g.count..' open issues. Choose one in the next window.' or '')
        props.rating='Lightroom '..(p:getRawMetadata('rating') or 0)..'/5   ·   AI '..(prop('aiRating')~='' and prop('aiRating')..'/5' or 'unrated')..'   ·   '..model.stage(p)
        page=math.floor((pos-1)/5)*5+1
        recount()
        for i=1,5 do
            local j=page+i-1
            local item=g.items[j]
            props['show'..i]=item~=nil
            props['photo'..i]=item and item.photo or p
            props['number'..i]=(pos==j and '▶ ' or '')..j
            props['mark'..i]=item and item.checked or false
        end
        props.back=pos>1;props.forward=pos<#g.items
        props.actions={{title='Review current photo and choose an action',value='individual'},{title='Open current photo in Lightroom',value='show'}}
        if #g.items>1 then
            local a=props.actions
            local options={a[1],a[2]}
            if review.sharedEligible(r) then
                options[#options+1]={title='Approve shared keyword for marked photos',value='approve'}
                options[#options+1]={title='Decline shared keyword for marked photos',value='decline'}
            end
            options[#options+1]={title='Mark checked issues already resolved, no keyword edits',value='resolve'}
            props.actions=options
        end
        props.action='individual'
        refreshing=false
    end
    props:addObserver('group',function()pos=1;refresh() end)
    refresh()
    local strip={spacing=8}
    for i=1,5 do
        local function click() if current().items[page+i-1] then pos=page+i-1;refresh() end end
        strip[#strip+1]=f:column{visible=bind('show'..i),
            f:catalog_photo{photo=bind('photo'..i),width=93,height=70,mouse_down=click},
            f:checkbox{title=bind('number'..i),value=bind('mark'..i)}}
        props:addObserver('mark'..i,function()
            if refreshing then return end
            local item=current().items[page+i-1]
            if item then item.checked=props['mark'..i];recount() end
        end)
    end
    local function mark(value)
        for _,item in ipairs(current().items) do item.checked=value end
        refresh()
    end
    local function line(k,h)
        return f:static_text{title=bind(k),width=372,height_in_lines=h}
    end
    local result=D.presentModalDialog{title='Review decisions',actionVerb='Continue',cancelVerb='Close',contents=f:column{
        bind_to_object=props,spacing=7,
        f:popup_menu{items=items,value=bind('group'),width=870},
        f:row{spacing=16,
            f:column{spacing=5,
                f:catalog_photo{photo=bind('photo'),width=500,height=340},
                f:row{f:push_button{title='Previous',enabled=bind('back'),action=function()pos=pos-1;refresh()end},
                    f:static_text{title=bind('counter'),width=330},
                    f:push_button{title='Next',enabled=bind('forward'),action=function()pos=pos+1;refresh()end}},
                f:row(strip),
                f:row{f:push_button{title='Mark group',action=function()mark(true)end},f:push_button{title='Clear marks',action=function()mark(false)end},
                    f:static_text{title=bind('total'),width=215}}},
            f:column{spacing=6,
                f:static_text{title='Why this needs review',font='<system/bold>'},line('reason',6),
                f:static_text{title='Proposed change',font='<system/bold>'},line('change',5),
                f:static_text{title='Current photograph',font='<system/bold>'},line('info',2),line('rating',2),line('metadata',6),
                f:popup_menu{items=bind('actions'),value=bind('action'),width=370},
                f:static_text{title='Continue to inspect the decision. Close leaves all issues open.',width=370,height_in_lines=2}}}
    }}
    if result~='ok' then return end
    local g=current()
    if props.action=='show' then
        local p=g.items[pos].photo
        cat:setSelectedPhotos(p,{p});return
    end
    local photos,snapshots={},{}
    for i,item in ipairs(g.items) do
        if (props.action=='individual' and i==pos) or (props.action~='individual' and item.checked) then
            photos[#photos+1]=item.photo;snapshots[#snapshots+1]=item.snapshot
        end
    end
    if #photos==0 then D.message('No photos marked','Mark the photos to include before choosing a group action.','info');return end
    review.run(props.action,photos,snapshots)
end
T.startAsyncTask(function()
    local ok,err=T.pcall(function() import('LrFunctionContext').callWithContext('Review decisions',run) end)
    if not ok then D.message('Review stopped',tostring(err),'critical') end
end)
