local capturedSelection=...
local T=import 'LrTasks'
local V=import 'LrView'
local D=import 'LrDialogs'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local function run(ctx)
    local cat=import('LrApplication').activeCatalog()
    local model,issues,review=mod('StudioModel'),mod('ReviewIssues'),mod('Review')
    local selected=capturedSelection or (cat:getTargetPhoto() and cat:getTargetPhotos() or {})
    local copy=mod('ReviewCopy')
    local groups=model.group(selected,issues,copy.question)
    if #groups==0 then
        if mod('CatalogueHealth').reviewConflicts(cat,selected) then return end
        if capturedSelection then
            D.message('No open decisions','There are no open decisions in the selected group.','info')
            return
        end
        if D.confirm('No open decisions in this selection','Open the outstanding review collection and select the photographs you want to compare.','Open queue','Cancel')=='ok' then review.run('queue') end
        return
    end
    local f=V.osFactory()
    local bind=V.bind
    -- A native image view owns exactly one LrPhoto for its whole lifetime.
    -- Bound the number of native views for unusually large selections.
    local blockSize=50
    local function pageOf(i) return math.floor((i-1)/5)*5+1 end
    local function frame(context,group,pos)
        local props=import('LrBinding').makePropertyTable(context)
        local items={}
        for i,entry in ipairs(groups) do
            local n=#entry.items
            local name=entry.items[1].photo:getFormattedMetadata('fileName') or ''
            local subject=copy.plantIdentification(entry.issue) and 'Plant identification' or entry.issue.category
            items[i]={title='Group '..i..'  ·  '..n..(n==1 and ' photo' or ' photos')..'  ·  '..subject..'  ·  '..name,value=i}
        end
        local g=groups[group]
        local p=g.items[pos].photo
        local first=math.floor((pos-1)/blockSize)*blockSize+1
        local last=math.min(first+blockSize-1,#g.items)
        local page=pageOf(pos)
        local display
        local root,nextFrame,unverified,decision
        props.group=group
        local function navigate(to,index)
            if not root or decision or nextFrame or not groups[to] or not groups[to].items[index] then return end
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
            props.hasMarks=n>0
            props.markedTitle='Marked ('..n..')'
        end
        local r=g.issue
        local plantIdentification=copy.plantIdentification(r)
        local identificationReason=copy.identificationReason(r)
        local replacement=#g.items==1 and g.count==1 and copy.replacement(p,r)
        local species=copy.species(p,r)
        if species then
            for _,item in ipairs(g.items) do
                if not copy.species(item.photo,r) then species=nil;break end
            end
        end
        local quick=g.count==1 and copy.quickLocation(p,r)
        local simple=g.count==1 and not r.key:match('^legacy%-') and review.sharedEligible(r)
        local function decide(mode,scope)
            if not root or nextFrame or decision or unverified or props.group~=group then return end
            if scope=='marked' and not props.hasMarks then return end
            decision={mode=mode,scope=scope}
            D.stopModalWithResult(root,'decision')
        end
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
            data.change=quick and 'Confirming clears the warning immediately. GPS and keywords stay unchanged.'
                or (g.count>1 and g.count..' questions for this photo. Review each one separately.'
                or (simple and 'Check the keyword and photo count before confirming.' or copy.guidance(r)))
            if species then
                data.change='Keep closes this suggestion immediately. You can check any replacement before applying it.'
            elseif replacement then
                data.change='Use opens a preview before applying. Keep closes this warning without changing the photo.'
            elseif plantIdentification then
                data.change=identificationReason or 'Choose a plant keyword or leave the plant unidentified.'
                if g.count>1 and not identificationReason then
                    data.change='Choose a plant keyword. Other review questions on this photo will stay open.'
                end
            elseif identificationReason and g.count==1 then
                data.change=identificationReason
            elseif copy.isLocation(r) and not quick then
                local _,context=copy.context(p,r)
                data.change=context
                if g.count>1 then data.change=data.change..'\n'..g.count..' questions for this photo.' end
            end
            data.rating='Lightroom '..(p:getRawMetadata('rating') or 0)..'/5   ·   AI '..(prop('aiRating')~='' and prop('aiRating')..'/5' or 'unrated')
            data.name=fmt('fileName')
            data.details=copy.details(p,r)
            local advice=prop('editingGuidance')
            if advice:match('%S') then
                data.details='Editing guidance\n'..advice..'\n\n'..data.details
            end
            return data
        end
        recount()
        -- Leave room for the native macOS button borders on all sides.
        local panelWidth,gap=372,18
        local third=(panelWidth-2*gap)/3
        local half=(panelWidth-gap)/2
        local actions={spacing=16}
        local function button(title,mode,scope,width)
            local args={title=title,width=width,action=function()decide(mode,scope)end}
            if scope=='marked' then args.enabled=bind('hasMarks') end
            return f:push_button(args)
        end
        local function row(label,mode)
            if #g.items==1 then
                actions[#actions+1]=button(label,mode,'one',panelWidth)
                return
            end
            actions[#actions+1]=f:column{spacing=10,
                f:static_text{title=label,font='<system/bold>',width=panelWidth},
                f:row{spacing=gap,
                    button('This photo',mode,'one',third),
                    button(bind('markedTitle'),mode,'marked',third),
                    button('All '..#g.items..' photos',mode,'all',third)}}
        end
        if species then
            row('Keep '..species.old,'keepSpecies')
            row('Replace with '..species.new..'…','useSpecies')
            row('Specify different species…','chooseSpecies')
        elseif replacement then
            actions[#actions+1]=button('Use '..replacement.new..'…','useLocation','one',panelWidth)
            actions[#actions+1]=button('Keep '..replacement.old,'keepLocation','one',panelWidth)
        elseif quick then
            row('Confirm location','resolve')
        elseif plantIdentification then
            row('Choose plant…','choosePlant')
            if g.count==1 then row('Leave plant unidentified','leavePlant') end
        elseif simple then
            row('Approve keyword','approve')
            row('Decline keyword','decline')
        elseif g.count==1 and not r.key:match('^legacy%-') then
            row(copy.isLocation(r) and 'Keep current location' or 'Mark as resolved','resolve')
        end
        if copy.isLocation(r) then
            row('Specify different location…','location')
        end
        if not replacement and not species then
            actions[#actions+1]=f:row{spacing=gap,
                button('Review individually…','individual','one',half),
                button('Open in Lightroom','show','one',half)}
        end
        local previews={place='overlapping'}
        local pages={place='overlapping'}
        local descriptions={}
        -- Lightroom supplies the clicked view. Never infer the sender from
        -- the order in which handlers were registered or dispatched.
        local byView,byPhoto={},{}
        local function thumbnailDown(sender)
            if not root or decision or nextFrame then return end
            local direct=byView[sender]
            local photo=sender and sender.photo
            local idx=direct or byPhoto[photo]
            if idx and photo and g.items[idx].photo~=photo then idx=nil end
            if idx and pageOf(idx)~=page then return end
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
        local left
        if #g.items==1 then
            left=f:column{spacing=10,f:view(previews),f:static_text{title=bind('counter'),width=500}}
        else
            left=f:column{spacing=5,
                    f:view(previews),
                    f:row{f:push_button{title='Previous',enabled=bind('previous'),action=function()navigate(group,pos-1)end},
                        f:static_text{title=bind('counter'),width=330},
                        f:push_button{title='Next',enabled=bind('following'),action=function()navigate(group,pos+1)end}},
                    f:view(pages),
                    f:row{f:push_button{title='Mark group',action=function()mark(true)end},f:push_button{title='Clear marks',action=function()mark(false)end},
                        f:static_text{title=bind('total'),width=215}}}
        end
        root=f:column{
            bind_to_object=props,spacing=7,
            f:popup_menu{items=items,value=bind('group'),width=870},
            f:row{spacing=16,
                left,
                f:column{spacing=6,
                    f:static_text{title=bind('reason'),font='<system/bold>',width=372,height_in_lines=2},
                    line('change',(plantIdentification or identificationReason) and 4
                        or ((g.count>1 or (copy.isLocation(r) and not quick)) and 3 or 2)),
                    f:spacer{height=4},f:column(actions),
                    f:spacer{height=10},
                    f:row{spacing=gap,
                    f:static_text{title='Current photograph',font='<system/bold>',width=panelWidth-gap-third},
                    f:push_button{title='Show details',width=third,action=function()
                        D.message(descriptions[pos].name,descriptions[pos].details,'info')
                    end}},
                    f:spacer{height=3},
                    line('info',2),line('rating',1),line('metadata',5),
                    f:static_text{title='Skip leaves this photo open for later.',width=370}}}
        }
        props:addObserver('group',function()
            if props.group~=group then navigate(props.group,1) end
        end)
        local result=D.presentModalDialog{title='Review decisions',actionVerb='Skip photo',cancelVerb='Close',contents=root}
        root=nil
        if nextFrame then return nextFrame end
        if props.group~=group then return end
        if result=='ok' then decision={mode='skip',scope='one'}
        elseif result~='decision' or not decision then return end
        if unverified then
            D.message('No decision made','Select the photo by number before continuing.','info')
            return {group=group,pos=pos}
        end
        assert(g.items[pos].photo==p,'Review photo changed. Reopen the review.')
        local mode,scope=decision.mode,decision.scope
        if mode=='show' then cat:setSelectedPhotos(p,{p});return end
        local photos,snapshots,remaining={},{},{}
        local before=0
        for i,item in ipairs(g.items) do
            if scope=='all' or (scope=='one' and i==pos) or (scope=='marked' and item.checked) then
                photos[#photos+1]=item.photo
                snapshots[#snapshots+1]=item.snapshot
            else
                remaining[#remaining+1]=item
                if i<pos then before=before+1 end
            end
        end
        assert(#photos>0,'No photos selected')
        if mode~='skip' then
            local check=mode=='keepLocation' and r.incorrect or (mode=='resolve' and quick or nil)
            local done=review.runNow(mode,photos,snapshots,check,r.key)
            if (species or mode=='choosePlant') and done and g.count>1 then
                local fresh=model.group({p},issues,copy.question)[1]
                if fresh then groups[group]=fresh;return {group=group,pos=1} end
            end
            if mode=='individual' or (mode=='location' and scope=='one') or mode=='useLocation' then
                local fresh=model.group({p},issues,copy.question)[1]
                if fresh then
                    if fresh.count<g.count then groups[group]=fresh;return {group=group,pos=1} end
                    return {group=group,pos=pos}
                end
            elseif not done then return {group=group,pos=pos} end
        end
        g.items=remaining
        if #remaining>0 then
            return {group=group,pos=before<#remaining and before+1 or 1}
        end
        table.remove(groups,group)
        if #groups>0 then return {group=group<=#groups and group or 1,pos=1} end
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
