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
    local leaf=path:match('[^|]+$')
    if leaf:sub(1,1)=='~' then return 'organisational' end
    local key=path:lower()
    local override=overrides and overrides[key]
    if override=='sufficient' or override=='broad' then return override end
    if sufficient[key] then return 'sufficient' end
    -- Positive refinement policy: only explicitly broad biological terms are candidates.
    local broad={bird=true,birds=true,mammal=true,mammals=true,insect=true,insects=true,plant=true,plants=true,flower=true,flowers=true,tree=true,trees=true,fungus=true,fungi=true,deer=true,bat=true,bats=true,duck=true,ducks=true,gull=true,gulls=true,butterfly=true,moth=true,bee=true,beetle=true,dragonfly=true,spider=true,grass=true,fern=true,mushroom=true}
    if M.identification(path)~='other' and broad[leaf:lower()] then return 'broad' end
    return 'sufficient'
end

-- Use exact local keyword identities AND paths. A changed descendant set needs fresh review.
function M.parentKey(index,path,children)
    local function token(p)
        return tostring(index[p].id)..':'..p:gsub('[^%w]',function(c) return string.format('%%%02X',c:byte()) end)
    end
    local parts={token(path)}
    for _,child in ipairs(children) do parts[#parts+1]=token(child) end
    return table.concat(parts,',')
end
function M.descriptive(path)
    return M.eligible(path) and not path:match('^~[^|]+$') and not path:match('|~[^|]+$')
end
-- Only suppress incoming assignments. Validated explicit correction targets must survive.
function M.suppress(final,current,automatic,corrections)
    local skip,required={},{}
    for _,c in ipairs(corrections) do required[c.replacement]=true end
    for child in pairs(final) do
        if M.descriptive(child) then
            local parent=child:match('^(.*)|[^|]+$')
            while parent do
                if final[parent] and not current[parent] and not required[parent] and M.descriptive(parent) then
                    skip[parent]=true
                end
                parent=parent:match('^(.*)|[^|]+$')
            end
        end
    end
    for path in pairs(skip) do final[path]=nil; automatic[path]=nil end
    return skip
end
function M.parents(index,direct,overrides,intent,evidence,mode,genre,exceptions)
    local subjects={}
    evidence=evidence or ""
    for path in evidence:gmatch("%[Botanical subject: ([^%]]+)%]") do subjects[path:lower()]=true end
    local legacy=genre and not evidence:find("[Botanical",1,true)
    local count=0
    if legacy then for p in pairs(direct) do local k=M.identification(p); if k=="plant" or k=="fungus" then count=count+1 end end end
    local flags={audited=true}
    local rows={}
    for path in pairs(direct) do
        local item=index[path]
        if item and M.eligible(path) and (path:match('^~[^|]+$') or path:match('|~[^|]+$') or item.children>0 or (M.completeness(path,overrides)=='broad' and M.identification(path)~='other')) then
            local descendants={}
            for child in pairs(direct) do
                if index[child] and M.descriptive(child) and M.descendant(path,child) then descendants[#descendants+1]=child end
            end
            table.sort(descendants)
            local leaf=path:match('[^|]+$')
            local completeness=M.completeness(path,overrides)
            local organisational=completeness=='organisational'
            local key=M.parentKey(index,path,descendants)
            local kept=#descendants>0 and ('\n'..(exceptions or '')..'\n'):find('\n'..key..'\n',1,true)
            local kind
            if organisational then kind='organisational'; flags.organisationparent=true
            elseif kept then kind='kept by reviewer'
            elseif #descendants>0 then kind='potentially redundant'; flags.redundantparent=true
            elseif completeness=='sufficient' then kind='sufficient identification'
            elseif (M.identification(path)=='plant' or M.identification(path)=='fungus')
                and mode~='Include' and (mode=='Dismiss' or not (subjects[path:lower()] or (legacy and count==1))) then
                kind=mode=='Dismiss' and 'botanical review dismissed' or 'no botanical subject evidence'
            else kind='unresolved'; flags.unresolvedparent=true; if intent~='Personal snapshot' then flags['identify'..M.identification(path)]=true end end
            if item.children>0 then flags.directparent=true end
            rows[#rows+1]={path=path,kind=kind,descendants=descendants,key=key,removable=not organisational and not kept and #descendants>0}
        end
    end
    table.sort(rows,function(a,b) return a.path<b.path end)
    local tokens,details={},{}
    for key in pairs(flags) do tokens[#tokens+1]=key end
    table.sort(tokens)
    for _,r in ipairs(rows) do
        local note=''
        if r.kind=='organisational' then
            note=r.path=='~WHAT' and ' (protected root)' or (#r.descendants==0 and ' (no direct descriptive descendant)' or ' (review in Catalogue Maintenance)')
        end
        r.note=note
        details[#details+1]=r.kind..': '..r.path..note
        for _,child in ipairs(r.descendants) do details[#details+1]='  -> '..child end
    end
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

