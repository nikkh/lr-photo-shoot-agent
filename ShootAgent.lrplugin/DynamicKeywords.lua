local M={}
M.header='PhotoID,PhotoUUID,BatchID,KeywordPath,Confidence,Evidence'
local roots={['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true}
local protected={['~who']=true,['~pets']=true,['~relationship']=true,['~project']=true}
local function norm(s) return s:lower():gsub('[%s%-%_]+','') end
function M.parts(path)
    local parts={}
    if #path>240 or path:find('[%c]') or path:find('||',1,true) or path:sub(1,1)=='|' or path:sub(-1)=='|' then return nil end
    for p in path:gmatch('[^|]+') do
        if #p>80 or p~=p:match('^%s*(.-)%s*$') or protected[p:lower()] then return nil end
        parts[#parts+1]=p
    end
    if #parts<3 or #parts>8 or not roots[parts[1]] or parts[#parts]:sub(1,1)=='~' then return nil end
    if parts[1]=='~WHAT' and parts[2]:lower()=='~occasion' then return nil end
    return parts
end
function M.decide(path,confidence,exact,exported,policy)
    local parts=M.parts(path)
    if not parts or not policy.assignable(path) then return nil,'Protected or invalid keyword path' end
    if path:match('^~PHOTOGRAPHY|~Viewpoint|') or path:match('^~PHOTOGRAPHY|~Inclination|') then
        return nil,'Use approved viewpoint or inclination vocabulary'
    end
    if confidence~='High' then return nil,'Identification or placement requires human confirmation' end
    if not exact[parts[1]] or not exported[parts[1]] then return nil,'Managed root unavailable' end
    local prefix=parts[1]
    for i=2,#parts do
        local nextPath=prefix..'|'..parts[i]
        if exact[nextPath] and not exported[nextPath] or exported[nextPath] and not exact[nextPath] then return nil,'Hierarchy changed since export' end
        if not exact[nextPath] then
            if parts[i]:sub(1,1)=='~' and i~=2 then return nil,'New nested organisational branch requires review' end
            local wanted=norm(parts[i])
            for candidate,k in pairs(exact) do
                local parent=candidate:match('^(.*)|[^|]+$')
                if parent==prefix or (i==#parts and candidate:sub(1,#parts[1]+1)==parts[1]..'|') then
                    if norm(k:getName())==wanted then return nil,'Possible duplicate: '..candidate end
                    for _,alias in ipairs(k:getSynonyms() or {}) do
                        if norm(alias)==wanted then return nil,'Possible synonym: '..candidate end
                    end
                end
            end
        end
        prefix=nextPath
    end
    return path,exact[path] and 'existing' or 'create'
end
function M.ensure(catalog,path,cache)
    if cache[path] then return cache[path] end
    local parent,name=path:match('^(.*)|([^|]+)$')
    assert(parent,'Cannot create managed root')
    local p=M.ensure(catalog,parent,cache)
    local k=assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',p,false),'Cannot create '..path)
    cache[path]=k
    return k
end
return M
