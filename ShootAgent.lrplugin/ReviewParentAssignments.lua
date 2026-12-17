local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Views=import 'LrView'
local Context=import 'LrFunctionContext'
local Binding=import 'LrBinding'
local q=dofile(Paths.child(_PLUGIN.path,'QualityIndex.lua'))
local eligibility=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local Progress=import 'LrProgressScope'
local UUID=import 'LrUUID'
local function inspect(p,index,ids,overrides,choice,action)
    local _,_,rows=q.compute(p,index,ids,overrides)
    local matches={}
    for _,r in ipairs(rows) do
        if (choice=='*' or r.path==choice) and
            ((action=='reset' and r.kind=='kept by reviewer') or (action~='reset' and r.removable)) then
            matches[#matches+1]=r
        end
    end
    return matches,rows
end

local function preview(folder,plan,action)
    local path=Paths.child(folder,'Parent-review-'..UUID.generateUUID()..'.csv')
    local file=assert(io.open(path,'wb'))
    local function field(x)
        x=tostring(x)
        if x:find('^%s*[=+@%-]') then x="'"..x end
        return '"'..x:gsub('"','""')..'"'
    end
    local ok,err=pcall(function()
        assert(file:write('PhotoID,Filename,Action,DirectParent,DirectDescendants\n'))
        for _,e in ipairs(plan) do
            for _,r in ipairs(e.rows) do
                assert(file:write(table.concat({field(e.photo.localIdentifier),field(e.name),field(action),
                    field(r.path),field(table.concat(r.descendants,' / '))},',')..'\n'))
            end
        end
    end)
    assert(file:close())
    assert(ok,err)
    return path
end

local function run(context)
    local catalog=App.activeCatalog()
    local scope=Dialogs.confirm('Review parent keywords','Scan picked green stills in the selection or the entire catalogue. A preview comes before changes.','Selection','Cancel','Entire catalogue')
    if scope~='ok' and scope~='other' then return end
    local all=scope=='other'
    if not all and not catalog:getTargetPhoto() then return Dialogs.message('Select photographs first') end
    local photos=all and catalog:getAllPhotos() or catalog:getTargetPhotos()
    local progress=Progress{title='Checking parent keywords',functionContext=context}
    progress:setCancelable(true)
    local index,ids=q.build(catalog)
    local overrides=q.overrides(catalog)
    local counts,entries={},{}
    local org,protected,alone=0,0,0
    for i,p in ipairs(photos) do
        if progress:isCanceled() then return end
        if eligibility.ready(p) then
            local _,rows=inspect(p,index,ids,overrides,'*','remove')
            local entry={photo=p,rows=rows,prior=p:getPropertyForPlugin(_PLUGIN,'parentExceptions') or ''}
            for _,r in ipairs(rows) do
                if r.removable or r.kind=='kept by reviewer' then
                    local c=counts[r.path] or {open=0,kept=0}
                    counts[r.path]=c
                    if r.removable then c.open=c.open+1 else c.kept=c.kept+1 end
                    if not entry.listed then entries[#entries+1]=entry; entry.listed=true end
                elseif r.kind=='organisational' then
                    if r.path=='~WHAT' then protected=protected+1
                    elseif #r.descendants==0 then alone=alone+1
                    else org=org+1 end
                end
            end
        end
        if i%100==0 then progress:setPortionComplete(i,#photos); Tasks.yield() end
    end
    progress:done()
    local note=string.format('Organisational assignments excluded: %d protected roots, %d without descriptive descendants, %d for Catalogue Maintenance.',protected,alone,org)
    if #entries==0 then return Dialogs.message('No descriptive parent pairs found',note,'info') end
    local paths={}
    for path in pairs(counts) do paths[#paths+1]=path end
    table.sort(paths)
    local items={}
    for _,path in ipairs(paths) do
        local c=counts[path]
        items[#items+1]={title=path..' ('..c.open..' open, '..c.kept..' kept)',value=path}
    end
    items[#items+1]={title='All descriptive parent paths',value='*'}
    local props=Binding.makePropertyTable(context)
    props.path=paths[1]; props.action='remove'
    local f=Views.osFactory()
    if Dialogs.presentModalDialog{title='Review parent keywords',actionVerb='Preview',contents=f:column{
        bind_to_object=props,
        f:static_text{title=(all and 'Entire catalogue' or 'Selection')..' — '..#entries..' photographs with open or kept pairs'},
        f:popup_menu{items=items,value=Views.bind('path'),width_in_chars=72},
        f:popup_menu{items={{title='Remove redundant assignments',value='remove'},
            {title='Keep these combinations',value='keep'},{title='Reopen kept combinations',value='reset'}},value=Views.bind('action')},
        f:static_text{title=note,width_in_chars=72,height_in_lines=3}
    }}~='ok' then return end
    local choice,action=props.path,props.action
    local plan,targets,total={},{},0
    for _,e in ipairs(entries) do
        local rows={}
        for _,r in ipairs(e.rows) do
            if (choice=='*' or choice==r.path) and ((action=='reset' and r.kind=='kept by reviewer') or (action~='reset' and r.removable)) then
                rows[#rows+1]=r
            end
        end
        if #rows>0 then
            e.rows=rows
            e.name=e.photo:getFormattedMetadata('fileName') or tostring(e.photo.localIdentifier)
            total=total+#rows; plan[#plan+1]=e; targets[#targets+1]=e.photo
        end
    end
    if total==0 then return Dialogs.message('No matching assignments for this action') end
    local dest=Dialogs.runOpenPanel{title='Choose private preview and recovery folder',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
    if not dest or not dest[1] then return end
    local report=preview(dest[1],plan,action)
    local first=plan[1].rows[1]
    local msg=total..' assignments on '..#plan..' photos. First example:\n'..plan[1].name..' — '..first.path..'\n  -> '..first.descendants[1]..
        '\n\nFull preview saved to:\n'..report..'\n\n'
    local verb=({remove='Remove assignments',keep='Keep combinations',reset='Reopen combinations'})[action]
    msg=msg..(action=='remove' and 'Check the CSV for parents describing a separate subject. Nested parents may also be removed. The most specific keywords and all definitions remain.' or 'Only review preferences and indicators change. No keywords change.')
    if Dialogs.confirm(verb..'?',msg,verb,'Cancel')~='ok' then return end
    local work=Progress{title=verb,functionContext=context}
    work:setCancelable(false)
    work:setCaption('Preparing and checking the reviewed plan')
    Tasks.yield()
    local journal=action=='remove' and recovery.prepare(dest[1],targets,'Remove reviewed subject parents')
    layout.gate(catalog,verb,function()
        if journal then recovery.verifyBefore(journal) end
        local live,map=q.build(catalog)
        for _,e in ipairs(plan) do
            assert(eligibility.ready(e.photo) and (e.photo:getPropertyForPlugin(_PLUGIN,'parentExceptions') or '')==e.prior,'Eligibility or exceptions changed')
            local rows=inspect(e.photo,live,map,overrides,choice,action)
            assert(#rows==#e.rows,'Assignments changed since preview')
            e.expected=q.direct(e.photo,map)
            for i,r in ipairs(rows) do
                assert(r.key==e.rows[i].key,'Parent or descendants changed since preview')
                if journal then e.expected[r.path]=nil end
            end
        end
        work:setCaption('Updating assignments and quality indicators')
        for _,e in ipairs(plan) do
            local keys={}
            for k in e.prior:gmatch('[^\n]+') do keys[k]=true end
            for _,r in ipairs(e.rows) do
                if journal then e.photo:removeKeyword(live[r.path].keyword)
                else keys[r.key]=action=='keep' or nil end
            end
            if not journal then
                local list={}
                for k in pairs(keys) do list[#list+1]=k end
                table.sort(list)
                e.after=table.concat(list,'\n')
                e.photo:setPropertyForPlugin(_PLUGIN,'parentExceptions',e.after)
            end
            local flags,details=q.compute(e.photo,live,map,overrides)
            q.write(e.photo,flags,details)
        end
    end)
    work:setCaption('Verifying assignments')
    local live,map=q.build(catalog)
    for _,e in ipairs(plan) do
        local actual=q.direct(e.photo,map)
        for path in pairs(e.expected) do assert(actual[path] and live[path].id==index[path].id,'Retained keyword mismatch') end
        for path in pairs(actual) do assert(e.expected[path],'Unexpected assignment after review') end
        if not journal then assert((e.photo:getPropertyForPlugin(_PLUGIN,'parentExceptions') or '')==e.after,'Exception verification failed') end
    end
    if journal then recovery.finish(journal) end
    work:done()
    Dialogs.message('Parent review complete',#plan..' photographs updated.\n'..(journal and 'Recovery journal: '..journal.path or 'Review decisions can be changed in Review Parent Keywords.'),'info')
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Review parent assignments',function() Context.callWithContext('Review parent keywords',run) end)
    end)
    if not ok then Dialogs.message('Parent review failed',tostring(err)..'\nCheck the catalogue and journal before retrying.','critical') end
end)
