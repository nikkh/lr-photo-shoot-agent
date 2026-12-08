-- Ordered CSV plan, simulated before any writes. No keyword definitions deleted.
local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local UUID=import 'LrUUID'
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local gate=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua')).gate
local M={}
local function readPlan(path)
    local f=assert(io.open(path,'rb')); local s=f:read('*a'); f:close()
    assert(#s<=1024*1024,'Plan too large')
    s=s:gsub('^\239\187\191',''):gsub('\r\n','\n')
    local rows,row,field={}, {}, ''
    local state='start'
    local function finish() row[#row+1]=field; field=''; state='start' end
    local function endrow() finish(); rows[#rows+1]=row; row={} end
    local i=1
    while i<=#s do
        local c=s:sub(i,i)
        if state=='quoted' then
            if c=='"' then
                if s:sub(i+1,i+1)=='"' then field=field..'"'; i=i+1 else state='closed' end
            else field=field..c end
        elseif c==',' then finish()
        elseif c=='\n' then endrow()
        elseif state=='closed' then error('Unexpected character after quote')
        elseif c=='"' then assert(state=='start','Unexpected quote'); state='quoted'
        else field=field..c; state='plain' end
        i=i+1
    end
    assert(state~='quoted','Unclosed quote')
    if #row>0 or state~='start' or field~='' then endrow() end
    assert(rows[1] and table.concat(rows[1],',')=='Operation,SourcePath,Value','Expected Operation,SourcePath,Value')
    table.remove(rows,1)
    assert(#rows>0 and #rows<=2000,'Expected 1–2000 operations')
    for i,r in ipairs(rows) do assert(#r==3,'Wrong field count at row '..(i+1)) end
    return rows
end
local roots={['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true}
local protected={['~who']=true,['~pets']=true,['~relationship']=true,['~project']=true}
local function validName(s)
    return #s>0 and #s<=120 and not s:find('[|%c]') and not s:match('^%s') and not s:match('%s$')
end
local function parentPath(p) return p:match('^(.*)|[^|]+$') end
local function leaf(p) return p:match('[^|]+$') end
local function under(p,base) return p==base or p:sub(1,#base+1)==base..'|' end
local function permitted(p)
    if not roots[p:match('^[^|]+')] then return false end
    for part in p:gmatch('[^|]+') do if protected[part:lower()] then return false end end
    return true
end
local function snapshot(catalog)
    local nodes={}
    local function walk(k,parent,blocked)
        local name=k:getName(); local p=parent and parent..'|'..name or name
        local a=k:getAttributes()
        assert(not nodes[p],'Duplicate path: '..p)
        blocked=blocked or not permitted(p) or a.keywordType=='person'
        local aliases=k:getSynonyms() or {}; table.sort(aliases)
        nodes[p]={id=tostring(k.localIdentifier),obj=k,blocked=blocked,export=a.includeOnExport,aliases=table.concat(aliases,'\31'),kind=a.keywordType or ''}
        for _,c in ipairs(k:getChildren()) do walk(c,p,blocked) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k,nil,false) end
    return nodes
end
local function signature(nodes)
    local a={}
    for p,n in pairs(nodes) do a[#a+1]=p..'\30'..n.id..'\30'..tostring(n.export)..'\30'..n.aliases..'\30'..n.kind end
    table.sort(a); return table.concat(a,'\n')
end
local function simulate(nodes,rows)
    local plan={}
    local function exists(p)
        local n=assert(nodes[p],'Missing path: '..p)
        assert(not n.blocked,'Protected path: '..p); return n
    end
    local function vacant(p,except)
        for q in pairs(nodes) do assert(q==except or q:lower()~=p:lower(),'Destination collision: '..p) end
    end
    for i,r in ipairs(rows) do
        local op,p,v=r[1],r[2],r[3]
        assert(permitted(p),'Unsupported or protected path: '..p)
        local e={op=op,p=p,v=v}
        if op=='CREATE' then
            local parent=assert(parentPath(p),'Cannot create root')
            exists(parent); assert(validName(leaf(p)) and leaf(p):sub(1,1)=='~','CREATE requires organisational name')
            assert(v=='false','CREATE requires false export setting'); vacant(p)
            nodes[p]={id='new:'..i,export=false,aliases='',kind='',blocked=false}
        else
            local n=exists(p); assert(parentPath(p),'Cannot modify root')
            if op=='RENAME' or op=='MOVE' then
                local target
                if op=='RENAME' then assert(validName(v),'Invalid name'); target=parentPath(p)..'|'..v
                else exists(v); assert(not under(v,p),'Cannot move into own subtree'); target=v..'|'..leaf(p) end
                assert(target~=p and permitted(target),'Invalid destination: '..target)
                vacant(target,p)
                local changes={}
                for q,a in pairs(nodes) do
                    if under(q,p) then assert(not a.blocked,'Protected descendant: '..q); changes[q]=a end
                end
                for q in pairs(changes) do nodes[q]=nil end
                for q,a in pairs(changes) do local t=target..q:sub(#p+1); assert(not nodes[t],'Collision: '..t); nodes[t]=a end
                e.target=target
            elseif op=='EXPORT' then
                assert(v=='true' or v=='false','EXPORT expects true or false')
                n.export=v=='true'
            elseif op=='MERGE' then
                local dst=exists(v)
                assert(p~=v and not under(v,p),'Invalid merge target')
                for q in pairs(nodes) do assert(q==p or not under(q,p),'Merge source must be a leaf') end
                e.sourceID=n.id; e.destID=dst.id
            else error('Unsupported operation: '..op) end
        end
        plan[#plan+1]=e
    end
    return plan,nodes
end
local function assignments(catalog)
    local out={}
    for _,p in ipairs(catalog:getAllPhotos()) do
        local id=tostring(p.localIdentifier); local ids={}
        for _,k in ipairs(p:getRawMetadata('keywords') or {}) do ids[tostring(k.localIdentifier)]=true end
        out[id]={photo=p,ids=ids}
    end
    return out
end
local function sameAssignments(expected,actual)
    for id,e in pairs(expected) do
        local a=assert(actual[id],'Missing photo: '..id)
        for k in pairs(e.ids) do assert(a.ids[k],'Missing keyword assignment on photo '..id) end
        for k in pairs(a.ids) do assert(e.ids[k],'Unexpected keyword assignment on photo '..id) end
    end
    for id in pairs(actual) do assert(expected[id],'Unexpected photo: '..id) end
end
local function execute(catalog,plan,expected,initial,before)
    local live=snapshot(catalog); assert(signature(live)==initial,'Hierarchy changed; preview again')
    sameAssignments(before,assignments(catalog))
    local newIDs={}
    for _,e in ipairs(plan) do
        local current=snapshot(catalog)
        local n=current[e.p]; local k=n and n.obj
        gate(catalog,'Restructure keyword: '..e.op,function()
        if e.op=='CREATE' then
            local parent=assert(current[parentPath(e.p)]).obj
            assert(catalog:createKeyword(leaf(e.p),{},false,parent,false),'Create failed: '..e.p)
        elseif e.op=='RENAME' then
            assert(k and type(k.setAttributes)=='function','Rename unsupported')
            assert(k:setAttributes{keywordName=e.v,ignoreCase=false}~=false,'Rename rejected')
        elseif e.op=='MOVE' then
            assert(k and type(k.setParent)=='function','Move unsupported')
            local dest=assert(current[e.v]).obj
            k:setParent(dest)
        elseif e.op=='EXPORT' then
            assert(k:setAttributes{includeOnExport=e.v=='true'}~=false,'Export setting rejected')
        elseif e.op=='MERGE' then
            local dst=assert(current[e.v]).obj
            local srcID,dstID=n.id,tostring(dst.localIdentifier)
            for _,a in pairs(before) do
                if a.ids[srcID] then
                    if not a.ids[dstID] then a.photo:addKeyword(dst); a.ids[dstID]=true end
                    -- Source assignment deliberately retained until native manual deletion.
                end
            end
        end
        end)
        -- Lightroom keyword reads may not reflect pending writes until the gate returns.
        local after=snapshot(catalog)
        if e.op=='CREATE' then
            assert(after[e.p],'Created keyword missing: '..e.p)
        elseif e.op=='RENAME' or e.op=='MOVE' then
            assert(after[e.target] and after[e.target].id==n.id,'Committed '..e.op..' not verified: '..e.p)
        elseif e.op=='EXPORT' then
            assert(after[e.p] and after[e.p].export==(e.v=='true'),'Committed export flag not verified: '..e.p)
        end
    end
    local actual=snapshot(catalog)
    for p,n in pairs(expected) do
        local a=assert(actual[p],'Missing expected keyword: '..p)
        assert(n.id:sub(1,4)=='new:' or a.id==n.id,'Keyword identity changed: '..p)
        assert(a.export==n.export and a.aliases==n.aliases and a.kind==n.kind,'Keyword attributes changed: '..p)
    end
    for p in pairs(actual) do assert(expected[p],'Unexpected keyword: '..p) end
    sameAssignments(before,assignments(catalog))
end
function M.run(apply)
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            guard.run('Keyword hierarchy restructuring',function()
                local selected=Dialogs.runOpenPanel{title='Select ordered restructuring CSV',canChooseFiles=true,canChooseDirectories=false,allowsMultipleSelection=false,fileTypes={'csv'}}
                if not selected then return end
                local catalog=App.activeCatalog()
                local rows=readPlan(selected[1]); local nodes=snapshot(catalog); local initial=signature(nodes)
                local plan,expected=simulate(nodes,rows)
                local counts={}; for _,e in ipairs(plan) do counts[e.op]=(counts[e.op] or 0)+1 end
                local lines={}; for op,n in pairs(counts) do lines[#lines+1]=op..': '..n end; table.sort(lines)
                local summary=#plan..' validated operations\n'..table.concat(lines,'\n')..'\nMERGE copies assignments only; delete redundant definitions manually after verification.'
                if not apply then Dialogs.message('Restructuring preview passed',summary..'\nNo catalogue changes made.','info'); return end
                local before=assignments(catalog)
                -- Confirm SDK capability before entering write gate.
                local current=snapshot(catalog)
                for _,e in ipairs(plan) do
                    if e.op=='MOVE' or e.op=='RENAME' or e.op=='EXPORT' then
                        for _,n in pairs(current) do
                            if not n.blocked then
                                assert(type(n.obj[e.op=='MOVE' and 'setParent' or 'setAttributes'])=='function','Required SDK method unavailable')
                                break
                            end
                        end
                    end
                end
                if Dialogs.confirm('Apply keyword restructuring?',summary..'\nEach operation commits separately; earlier operations may remain if a later one fails. Take a current catalogue backup first. Smart Collection rules and stored review paths are not rewritten.','Apply','Cancel')~='ok' then return end
                execute(catalog,plan,expected,initial,before)
                Dialogs.message('Restructuring verified',summary..'\nKeyword paths, attributes and photo assignments verified.','info')
            end)
        end)
        if not ok then Dialogs.message('Keyword restructuring failed',tostring(err)..'\nIf applying, inspect the catalogue before retrying; use your backup if necessary.','critical') end
    end)
end
return M
