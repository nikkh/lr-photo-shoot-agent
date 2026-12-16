-- Pure policy: no SDK or catalogue writes.
local M={}
local protected={['~who']=true,['~pets']=true,['~relationship']=true,['~occasion']=true,['~project']=true}
function M.eligible(path)
    if path~='~WHAT' and path:sub(1,6)~='~WHAT|' then return false end
    for part in path:gmatch('[^|]+') do if protected[part:lower()] then return false end end
    return true
end
function M.descendant(parent,path)
    return path:sub(1,#parent+1)==parent..'|'
end
local species={bird='bird',birds='bird',mammal='mammal',mammals='mammal',insect='insect',insects='insect',plant='plant',plants='plant',flower='plant',flowers='plant',tree='plant',trees='plant',fungus='fungus',fungi='fungus'}
function M.identification(path)
    local lower=path:lower()
    if lower:find('~plants',1,true) then return 'plant' end
    if lower:find('~fungi',1,true) then return 'fungus' end
    for part in lower:gmatch('[^|]+') do if species[part] then return species[part] end end
    return 'other'
end
-- Explicit semantic defaults, scoped by full path, not ambiguous leaf names.
local sufficient={}
local mammal='~WHAT|~Living Things|~Animals|mammal|'
for _,name in ipairs({'dog','puppy','cat','horse','cow','domestic cattle','sheep','goat','pig','donkey','alpaca','llama','rabbit','fox','Grey Squirrel'}) do
    sufficient[(mammal..name):lower()]=true
end
sufficient['~what|~living things|~animals|mammal|dog|puppy']=true
function M.completeness(path,overrides)
    local leaf=path:match('[^|]+
    local flags={audited=true}
    local rows={}
    for path in pairs(direct) do
        local item=index[path]
        if item and M.eligible(path) and item.children>0 then
            local descendants={}
            for child in pairs(direct) do
                if index[child] and M.descendant(path,child) then descendants[#descendants+1]=child end
            end
            table.sort(descendants)
            local leaf=path:match('[^|]+$')
            local completeness=M.completeness(path,overrides)
            local organisational=completeness=='organisational'
            local kind
            if organisational then kind='organisational'; flags.organisationparent=true
            elseif #descendants>0 then kind='potentially redundant'; flags.redundantparent=true
            elseif completeness=='sufficient' then kind='sufficient identification'
            else kind='unresolved'; flags.unresolvedparent=true; flags['identify'..M.identification(path)]=true end
            flags.directparent=true
            rows[#rows+1]={path=path,kind=kind,descendants=descendants,removable=not organisational and #descendants>0}
        end
    end
    table.sort(rows,function(a,b) return a.path<b.path end)
    local tokens,details={},{}
    for key in pairs(flags) do tokens[#tokens+1]=key end
    table.sort(tokens)
    for _,r in ipairs(rows) do details[#details+1]=r.kind..': '..r.path end
    return table.concat(tokens,' '),table.concat(details,'\n'),rows
end
M.workGenres={
 'wildlife photography','abstract photography','astrophotography','architectural photography',
 'landscape photography','still life photography','documentary photography'
}
function M.genrePaths()
    local out={}
    for _,name in ipairs(M.workGenres) do
        local prefix='~PHOTOGRAPHY|~Genre|'
        if name=='wildlife photography' then prefix=prefix..'nature photography|' end
        out[prefix..name]=true
    end
    return out
end
function M.intentCandidate(state,direct)
    if (state.intentOverride or '')~='' then return false end
    local v=state.photographicIntent or ''
    if v~='' and v~='Undetermined' then return false end
    for path in pairs(M.genrePaths()) do if direct[path] then return true end end
    return false
end
return M
)
    if leaf:sub(1,1)=='~' then return 'organisational' end
    local key=path:lower()
    local override=overrides and overrides[key]
    if override=='sufficient' or override=='broad' then return override end
    if sufficient[key] then return 'sufficient' end
    -- Unknown descriptive parent semantics remain candidates for review.
    return 'broad'
end
function M.parents(index,direct,overrides)
    local flags={audited=true}
    local rows={}
    for path in pairs(direct) do
        local item=index[path]
        if item and M.eligible(path) and item.children>0 then
            local descendants={}
            for child in pairs(direct) do
                if index[child] and M.descendant(path,child) then descendants[#descendants+1]=child end
            end
            table.sort(descendants)
            local leaf=path:match('[^|]+$')
            local organisational=leaf:sub(1,1)=='~'
            local kind
            if organisational then kind='organisational'; flags.organisationparent=true
            elseif #descendants>0 then kind='potentially redundant'; flags.redundantparent=true
            else kind='unresolved'; flags.unresolvedparent=true; flags['identify'..M.identification(path)]=true end
            flags.directparent=true
            rows[#rows+1]={path=path,kind=kind,descendants=descendants,removable=not organisational and #descendants>0}
        end
    end
    table.sort(rows,function(a,b) return a.path<b.path end)
    local tokens,details={},{}
    for key in pairs(flags) do tokens[#tokens+1]=key end
    table.sort(tokens)
    for _,r in ipairs(rows) do details[#details+1]=r.kind..': '..r.path end
    return table.concat(tokens,' '),table.concat(details,'\n'),rows
end
M.workGenres={
 'wildlife photography','abstract photography','astrophotography','architectural photography',
 'landscape photography','still life photography','documentary photography'
}
function M.genrePaths()
    local out={}
    for _,name in ipairs(M.workGenres) do
        local prefix='~PHOTOGRAPHY|~Genre|'
        if name=='wildlife photography' then prefix=prefix..'nature photography|' end
        out[prefix..name]=true
    end
    return out
end
function M.intentCandidate(state,direct)
    if (state.intentOverride or '')~='' then return false end
    local v=state.photographicIntent or ''
    if v~='' and v~='Undetermined' then return false end
    for path in pairs(M.genrePaths()) do if direct[path] then return true end end
    return false
end
return M
