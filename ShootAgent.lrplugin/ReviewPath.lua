-- Resolve historical paths without mutating the review ledger.
local M={}
local function parts(p)
    local out={}
    for s in p:gmatch('[^|]+') do out[#out+1]=s end
    return out
end
local function norm(s) return s:lower() end
function M.resolve(path,idx,allowed,eligible,allowNew)
    if path=='' then return '',nil end
    if path:find('[%c]') or path:find('||',1,true) or path:sub(1,1)=='|' or path:sub(-1)=='|' then
        return '', 'Historical path is invalid or grouped; review manually.'
    end
    if idx[path] and allowed(path) and eligible(idx[path]) then return path,nil end
    local old=parts(path)
    if #old<2 then return '', 'Historical path is incomplete.' end
    local root,leaf=old[1],old[#old]
    for _,part in ipairs(old) do
        if ({['~who']=true,['~pets']=true,['~relationship']=true,['~project']=true})[part:lower()] then
            return '', 'Protected historical path; no automatic remapping.'
        end
    end
    local rewritten=path
    local biologicalPrefix
    if root=='~WHAT' then
        local branches={['~animals']='~Animals',['~animal']='~Animals',['~plant']='~Plants',['~plants']='~Plants',['~fungi']='~Fungi',['~fungus']='~Fungi'}
        local branch=branches[old[2]:lower()]
        if branch then
            biologicalPrefix='~WHAT|~Living Things|'..branch..'|'
            local tail={}
            for i=3,#old do tail[#tail+1]=old[i] end
            if tail[1] and tail[1]:lower()=='birds' then tail[1]='bird' end
            rewritten='~WHAT|~Living Things|'..branch..(#tail>0 and '|'..table.concat(tail,'|') or '')
        elseif old[2]:lower()=='~concept' or old[2]:lower()=='concept' or old[2]:lower()=='~occasion' or old[2]:lower()=='~event' then
            return '', 'Retired classification; choose a current keyword manually.'
        end
        if leaf:lower():match('^former ') or leaf:lower()=='boarded-up building' or leaf:lower()=='repurposed building' then
            return '', 'Retired compound keyword; review its separate subject and characteristic.'
        end
    elseif root=='~WHERE' then
        local country=old[2]:lower()
        if ({england=true,scotland=true,wales=true,['northern ireland']=true})[country] then
            rewritten='~WHERE|United Kingdom|'..table.concat(old,'|',2)
        elseif country=='usa' then
            rewritten='~WHERE|United States'..(#old>2 and '|'..table.concat(old,'|',3) or '')
        end
    end
    if idx[rewritten] and allowed(rewritten) and eligible(idx[rewritten]) then
        return rewritten,'Historical path updated to the current hierarchy.'
    end
    local matches={}
    for candidate,k in pairs(idx) do
        if candidate:sub(1,#root+1)==root..'|' and allowed(candidate) and eligible(k) then
            local cp=parts(candidate)
            local match=norm(cp[#cp])==norm(leaf)
            for _,alias in ipairs(k:getSynonyms() or {}) do if norm(alias)==norm(leaf) then match=true end end
            if biologicalPrefix then match=match and candidate:sub(1,#biologicalPrefix)==biologicalPrefix end
            -- Never use a similarly named locality in another country.
            if root=='~WHERE' then
                local rp=parts(rewritten)
                match=match and norm(cp[2])==norm(rp[2])
                if #rp>=4 and rp[2]=='United Kingdom' then match=match and norm(cp[3] or '')==norm(rp[3]) end
            end
            if match then matches[#matches+1]=candidate end
        end
    end
    table.sort(matches)
    if #matches==1 then return matches[1],'Historical path matched by unique name or synonym; confirm identity.' end
    if #matches>1 then return '', 'Ambiguous historical path; select the correct current keyword: '..table.concat(matches,'; ') end
    -- A new leaf is permissible only under an existing, current parent.
    local parent=rewritten:match('^(.*)|[^|]+$')
    if allowNew and allowed(rewritten) and parent and idx[parent] and not idx[rewritten] then
        return rewritten, rewritten~=path and 'Historical parent updated; new keyword requires approval.' or nil
    end
    return '', 'Historical keyword could not be matched to the current hierarchy; edit the proposal.'
end
return M
