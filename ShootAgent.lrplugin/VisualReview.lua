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
        items[i]={title='Group '..i..'  ·  '..#g.items..(#g.items==1 and ' photo' or ' photos')..'  ·  '..g.issue.category..'  ·  '..summary,value=i}
    end
    -- A native image view owns exactly one LrPhoto for its whole lifetime.
    -- Navigation builds a fresh frame. Old callbacks cannot retarget a decision.
    local function frame(context,group,pos)
        local props=import('LrBinding').makePropertyTable(context)
        local g=groups[group]
        local p=g.items[pos].photo
        local page=math.floor((pos-1)/5)*5+1
        local root,nextFrame
        props.group=group
        local function navigate(to,index)
            if not root or nextFrame or not groups[to] or not groups[to].items[index] then return end
            nextFrame={group=to,pos=index}
            D.stopModalWithResult(root,'navigate')
        end
        local function recount()
            local n=0
            for _,item in ipairs(g.items) do if item.checked then n=n+1 end end
            props.total=n..' marked in this group'
        end
        local function fmt(k) return p:getFormattedMetadata(k) or '' end
        local function prop(k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
        local iso=tostring(fmt('isoSpeedRating')):gsub('^%s*[Ii][Ss][Oo]%s*','')
        if iso~='' then iso='ISO '..iso end
        props.counter='Photo '..pos..' of '..#g.items..'    •    '..fmt('fileName')
        props.info=fmt('cameraModel')..'   '..fmt('lens')..'\n'..fmt('focalLength')..'   '..fmt('exposure')..'   '..iso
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
        local evidence=prop('gpsEvidence')
        if r.key:match('^gps%-repeated') and prop('gpsStatus')=='Approximate GPS' and evidence~='' then
            props.reason='Earlier warning — '..r.reason
            props.change='Current estimate — '..evidence..'\nCheck the location. Resolving the warning keeps the GPS and keywords.'
        end
        recount()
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
        local strip={spacing=8}
        local last=math.min(page+4,#g.items)
        for j=page,last do
            local idx=j
            local item=g.items[idx]
            local key='mark'..idx
            props[key]=item.checked or false
            strip[#strip+1]=f:column{
                f:catalog_photo{photo=item.photo,width=93,height=66,mouse_down=function()
                    if idx~=pos then navigate(group,idx) end
                end},
                f:checkbox{title=(pos==idx and '▶ ' or '')..idx,value=bind(key)}}
            props:addObserver(key,function()
                item.checked=props[key]==true
                recount()
            end)
        end
        local function mark(value)
            for _,item in ipairs(g.items) do item.checked=value end
            for i=page,last do props['mark'..i]=value end
            recount()
        end
        local function line(k,h)
            return f:static_text{title=bind(k),width=372,height_in_lines=h}
        end
        root=f:column{
            bind_to_object=props,spacing=7,
            f:popup_menu{items=items,value=bind('group'),width=870},
            f:row{spacing=16,
                f:column{spacing=5,
                    f:catalog_photo{photo=p,width=500,height=305},
                    f:row{f:push_button{title='Previous',enabled=pos>1,action=function()navigate(group,pos-1)end},
                        f:static_text{title=bind('counter'),width=330},
                        f:push_button{title='Next',enabled=pos<#g.items,action=function()navigate(group,pos+1)end}},
                    f:row(strip),
                    f:row{f:push_button{title='Mark group',action=function()mark(true)end},f:push_button{title='Clear marks',action=function()mark(false)end},
                        f:static_text{title=bind('total'),width=215}}},
                f:column{spacing=6,
                    f:static_text{title='Reason recorded at review time',font='<system/bold>'},line('reason',6),
                    f:static_text{title='Proposed change',font='<system/bold>'},line('change',4),
                    f:static_text{title='Current photograph',font='<system/bold>'},line('info',2),line('rating',1),line('metadata',5),
                    f:popup_menu{items=bind('actions'),value=bind('action'),width=370},
                    f:static_text{title='Continue to inspect the decision. Close leaves all issues open.',width=370,height_in_lines=2}}}
        }
        props:addObserver('group',function()
            if props.group~=group then navigate(props.group,1) end
        end)
        local result=D.presentModalDialog{title='Review decisions',actionVerb='Continue',cancelVerb='Close',contents=root}
        root=nil
        if nextFrame then return nextFrame end
        if result~='ok' or props.group~=group then return end
        assert(g.items[pos].photo==p,'Review photo changed. Reopen the review.')

        if props.action=='show' then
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
    local state={group=1,pos=1}
    while state do
        import('LrFunctionContext').callWithContext('Review photograph',function(context)
            state=frame(context,state.group,state.pos)
        end)
    end
end
T.startAsyncTask(function()
    local ok,err=T.pcall(function() import('LrFunctionContext').callWithContext('Review decisions',run) end)
    if not ok then D.message('Review stopped',tostring(err),'critical') end
end)
