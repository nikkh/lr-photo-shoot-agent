local T=import 'LrTasks'
local V=import 'LrView'
local D=import 'LrDialogs'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local function run(ctx)
    local cat=import('LrApplication').activeCatalog()
    local model,issues,review=mod('StudioModel'),mod('ReviewIssues'),mod('Review')
    local selected=cat:getTargetPhoto() and cat:getTargetPhotos() or {}
    local copy=mod('ReviewCopy')
    local groups=model.group(selected,issues,copy.question)
    if #groups==0 then
        if D.confirm('No open decisions in this selection','Open the outstanding review collection and select the photographs you want to compare.','Open queue','Cancel')=='ok' then review.run('queue') end
        return
    end
    local f=V.osFactory()
    local bind=V.bind
    local items={}
    for i,g in ipairs(groups) do
        local summary=copy.question(g.items[1].photo,g.issue):gsub('[%c]',' ')
        if #summary>62 then
            local n=62
            while n>0 and summary:byte(n+1)>=128 and summary:byte(n+1)<192 do n=n-1 end
            summary=summary:sub(1,n)..'…'
        end
        items[i]={title='Group '..i..'  ·  '..#g.items..(#g.items==1 and ' photo' or ' photos')..'  ·  '..summary,value=i}
    end
    -- A native image view owns exactly one LrPhoto for its whole lifetime.
    -- Bound the number of native views for unusually large selections.
    local blockSize=50
    local function pageOf(i) return math.floor((i-1)/5)*5+1 end
    local function frame(context,group,pos)
        local props=import('LrBinding').makePropertyTable(context)
        local g=groups[group]
        local p=g.items[pos].photo
        local first=math.floor((pos-1)/blockSize)*blockSize+1
        local last=math.min(first+blockSize-1,#g.items)
        local page=pageOf(pos)
        local display
        local root,nextFrame,unverified
        props.group=group
        local function navigate(to,index)
            if not root or nextFrame or not groups[to] or not groups[to].items[index] then return end
            unverified=nil
            if to==group and index>=first and index<=last then
                display(index)
                return
            end
            nextFrame={group=to,pos=index}
            D.stopModalWithResult(root,'navigate')
        end
        local function recount()
            local n=0
            for _,item in ipairs(g.items) do if item.checked then n=n+1 end end
            props.total=n..' marked in this group'
        end
        local r=g.issue
        local function describe(p,pos)
            local data={}
            local function fmt(k) return p:getFormattedMetadata(k) or '' end
            local function prop(k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
            local iso=tostring(fmt('isoSpeedRating')):gsub('^%s*[Ii][Ss][Oo]%s*','')
            if iso~='' then iso='ISO '..iso end
            data.counter='Photo '..pos..' of '..#g.items..'    •    '..fmt('fileName')
            data.info=fmt('cameraModel')..'   '..fmt('lens')..'\n'..fmt('focalLength')..'   '..fmt('exposure')..'   '..iso
            local keys={}
            for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                if k:getAttributes().keywordType~='person' then keys[#keys+1]=k:getName() end
            end
            table.sort(keys)
            data.metadata=(p:getRawMetadata('dateTimeOriginalISO8601') or ''):sub(1,10)..'   '..fmt('title')..'\n'..table.concat(keys,', ')
            data.reason=copy.question(p,r)
            data.change=copy.guidance(r)..(g.count>1 and '\n'..g.count..' open issues. Choose one in the next window.' or '')
            data.rating='Lightroom '..(p:getRawMetadata('rating') or 0)..'/5   ·   AI '..(prop('aiRating')~='' and prop('aiRating')..'/5' or 'unrated')
            data.name=fmt('fileName')
            data.details=copy.details(p,r)
            return data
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
            options[#options+1]={title='Mark as resolved for marked photos',value='resolve'}
            props.actions=options
        end
        props.action='individual'
        local previews={place='overlapping'}
        local pages={place='overlapping'}
        local descriptions={}
        -- Lightroom supplies the clicked view. Never infer the sender from
        -- the order in which handlers were registered or dispatched.
        local byView,byPhoto,clicks={},{},{}
        local function thumbnailDown(sender)
            if not root or nextFrame then return end
            local direct=byView[sender]
            local photo=sender and sender.photo
            local idx=direct or byPhoto[photo]
            if idx and photo and g.items[idx].photo~=photo then idx=nil end
            if idx and pageOf(idx)~=page then return end
            if #clicks==12 then table.remove(clicks,1) end
            clicks[#clicks+1]=idx and tostring(idx) or '?'
            if not idx then
                unverified=true
                props.counter='Click the number below the photo to select it.'
                return
            end
            navigate(group,idx)
        end
        local strip
        for j=first,last do
            local idx=j
            local item=g.items[idx]
            local key='mark'..idx
            local function choose()
                if pageOf(idx)==page then navigate(group,idx) end
            end
            descriptions[idx]=describe(item.photo,idx)
            props[key]=item.checked or false
            props['visible'..idx]=idx==pos
            props['number'..idx]=(idx==pos and '▶ ' or '')..idx
            previews[#previews+1]=f:catalog_photo{photo=item.photo,width=500,height=305,visible=bind('visible'..idx)}
            if idx==pageOf(idx) then
                props['page'..idx]=idx==page
                strip={place='horizontal',spacing=8,visible=bind('page'..idx)}
            end
            local thumb=f:catalog_photo{photo=item.photo,width=93,height=66,mouse_down=thumbnailDown}
            byView[thumb]=idx
            byPhoto[item.photo]=idx
            strip[#strip+1]=f:column{
                thumb,
                f:row{spacing=3,
                    f:checkbox{title='',value=bind(key)},
                    f:push_button{title=bind('number'..idx),width=60,action=choose}}}
            if idx==last or idx%5==0 then pages[#pages+1]=f:view(strip) end
            props:addObserver(key,function()
                item.checked=props[key]==true
                recount()
            end)
        end
        -- No asynchronous image re-binding. One callback changes the target,
        -- its metadata and the visible controls before Lightroom repaints.
        display=function(index)
            if index~=pos then
                props['visible'..pos]=false
                props['number'..pos]=tostring(pos)
                if pageOf(index)~=page then
                    props['page'..page]=false
                    page=pageOf(index)
                    props['page'..page]=true
                end
                pos=index
                p=g.items[pos].photo
                props['number'..pos]='▶ '..pos
                props['visible'..pos]=true
            end
            local data=descriptions[pos]
            for _,key in ipairs({'counter','info','rating','metadata','reason','change'}) do
                if props[key]~=data[key] then props[key]=data[key] end
            end
            props.previous=pos>1
            props.following=pos<#g.items
        end
        display(pos)
        local function mark(value)
            for _,item in ipairs(g.items) do item.checked=value end
            for i=first,last do props['mark'..i]=value end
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
                    f:view(previews),
                    f:row{f:push_button{title='Previous',enabled=bind('previous'),action=function()navigate(group,pos-1)end},
                        f:static_text{title=bind('counter'),width=330},
                        f:push_button{title='Next',enabled=bind('following'),action=function()navigate(group,pos+1)end}},
                    f:view(pages),
                    f:row{f:push_button{title='Mark group',action=function()mark(true)end},f:push_button{title='Clear marks',action=function()mark(false)end},
                        f:static_text{title=bind('total'),width=215}}},
                f:column{spacing=6,
                    f:static_text{title=bind('reason'),font='<system/bold>',width=372,height_in_lines=3},
                    line('change',4),
                    f:push_button{title='Show details',action=function()
                        local history=#clicks>0 and table.concat(clicks,' → ') or 'None'
                        D.message(descriptions[pos].name,descriptions[pos].details..'\n\nThumbnail clicks — '..history,'info')
                    end},
                    f:static_text{title='Current photograph',font='<system/bold>'},line('info',2),line('rating',1),line('metadata',5),
                    f:popup_menu{items=bind('actions'),value=bind('action'),width=370},
                    f:static_text{title='Continue to review your choice. Close leaves everything unchanged.',width=370,height_in_lines=2}}}
        }
        props:addObserver('group',function()
            if props.group~=group then navigate(props.group,1) end
        end)
        local result=D.presentModalDialog{title='Review decisions',actionVerb='Continue',cancelVerb='Close',contents=root}
        root=nil
        if nextFrame then return nextFrame end
        if result~='ok' or props.group~=group then return end
        if unverified then
            D.message('No decision made','Lightroom could not identify the thumbnail. Reopen the review and select the photo by number.','info')
            return
        end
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
