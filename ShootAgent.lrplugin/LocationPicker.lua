-- Only catalogue keyword paths are used as identifiers. Display names may repeat.
local M={}
local function trim(s) return (s or ''):match('^%s*(.-)%s*$') end
function M.label(path)
    local names={}
    for name in path:gmatch('[^|]+') do
        if name~='~WHERE' then table.insert(names,1,name) end
    end
    return table.concat(names,'  ›  ')
end
function M.matches(places,query)
    local terms={}
    for word in trim(query):lower():gmatch('%S+') do terms[#terms+1]=word end
    local exact,direct,descendants={},{},{}
    local name=trim(query):lower()
    for _,item in ipairs(places) do
        local include=true
        local label=item.title:lower()
        for _,word in ipairs(terms) do
            if not label:find(word,1,true) then include=false;break end
        end
        if include then
            local leaf=item.value:match('[^|]+$'):lower()
            local bucket=leaf==name and exact or (leaf:find(name,1,true) and direct or descendants)
            bucket[#bucket+1]=item
        end
    end
    local selected=#exact==1 and exact[1].value or nil
    for _,bucket in ipairs({direct,descendants}) do
        for _,item in ipairs(bucket) do exact[#exact+1]=item end
    end
    return exact,selected
end
function M.choose(p,issue,index,allowed,assigned,count,title)
    count=count or 1
    local places,current,known={},{},{}
    local old=''
    for path,k in pairs(index) do
        if path:match('^~WHERE|') and allowed(path) then
            local item={title=M.label(path),value=path}
            places[#places+1]=item
            known[path]=true
            if assigned(p,k) then
                current[#current+1]=item
                if path==issue.incorrect then old=path end
            end
        end
    end
    local function byName(a,b) return a.title:lower()<b.title:lower() end
    table.sort(places,byName);table.sort(current,byName)
    local D=import 'LrDialogs'
    if #places==0 then
        D.message('No locations available','Add a location under ~WHERE in Lightroom first.','info')
        return
    end
    local V=import 'LrView'
    local f=V.osFactory()
    local bind=V.bind
    local proposal,remove
    import('LrFunctionContext').callWithContext('Choose location',function(ctx)
        local props=import('LrBinding').makePropertyTable(ctx)
        props.query='';props.child='';props.create=false
        if #current==1 and old=='' and (count>1 or issue.key:match('^gps%-repeated')) then old=current[1].value end
        props.old=old
        table.insert(current,1,{title='Keep existing location keywords',value=''})
        local function filter()
            local results,exact=M.matches(places,props.query)
            local n=#results
            local choice=exact or (n==1 and results[1].value or '')
            if n~=1 and not exact then
                table.insert(results,1,{title=n==0 and 'No matches — try a different search' or 'Choose from '..n..' locations',value=''})
            end
            props.results=results
            props.choice=choice
        end
        props:addObserver('query',filter)
        filter()
        local function text(title)
            return f:static_text{title=title,width=485}
        end
        local rows={spacing=9,bind_to_object=props,
            f:static_text{title=count>1 and ('Choose one location for '..count..' photos') or p:getFormattedMetadata('fileName') or '',font='<system/bold>'},
            text('Search existing locations by place, county or country'),
            f:edit_field{value=bind('query'),immediate=true,width=485},
            f:popup_menu{items=bind('results'),value=bind('choice'),width=485},
            text('To add a place, first find and select its parent above.'),
            f:checkbox{title='Add a new place under the selected location',value=bind('create')},
            f:edit_field{value=bind('child'),enabled=bind('create'),immediate=true,width=485}}
        if #current>1 then
            rows[#rows+1]=text(count>1 and 'Location keyword to remove from all selected photos' or 'Location keyword to remove from this photo')
            rows[#rows+1]=f:popup_menu{items=current,value=bind('old'),width=485}
        end
        rows[#rows+1]=text('Review the change before applying it. GPS stays unchanged.')
        local contents=f:column(rows)
        while D.presentModalDialog{title=title or 'Specify different location',contents=contents,actionVerb='Review change',cancelVerb='Cancel'}=='ok' do
            local parent=props.choice
            local valid=false
            for _,item in ipairs(M.matches(places,props.query)) do
                if item.value==parent then valid=true;break end
            end
            local name=trim(props.child)
            local target=valid and parent or ''
            local errorText
            if not valid then
                errorText='Select an existing location. To add a place, search for its parent first.'
            elseif props.create then
                if name=='' or name:find('[|%c]') or name:sub(1,1)=='~' or not allowed(parent..'|'..name) then
                    errorText='Enter one valid place name without hierarchy separators.'
                else
                    target=parent..'|'..name
                    for path in pairs(known) do
                        if path:lower()==target:lower() then target=path;break end
                    end
                end
            end
            if not errorText and props.old==target then errorText='Choose a different location or keep the existing keyword.' end
            if not errorText then
                proposal,remove=target,props.old or ''
                return
            end
            D.message('Check the location',errorText,'info')
        end
    end)
    return proposal,remove
end
return M
