local M={}
M.fields={'country','state','city','location'}
M.header='PhotoID,PhotoUUID,BatchID,KeywordPath,Country,State,City,Sublocation,Source,Confidence,Evidence'
local columns={country='Country',state='State',city='City',location='Sublocation'}
function M.sdkKey(k) return k=='state' and 'stateProvince' or k end
function M.read(p)
    local t={}
    for _,k in ipairs(M.fields) do t[k]=p:getFormattedMetadata(M.sdkKey(k)) or '' end
    return t
end
function M.same(a,b)
    for _,k in ipairs(M.fields) do if a[k]~=b[k] then return false end end
    return true
end
function M.propose(old,r,o,manifest,exact,exported,current)
    local t={}
    for _,k in ipairs(M.fields) do t[k]=old[k] end
    assert(r.Confidence=='High' or r.Confidence=='Uncertain','Invalid location confidence')
    assert(r.Evidence:match('%S') and #r.Evidence<=2048 and not r.Evidence:find('%z'),'Location evidence required')
    local sources={GPS=true,Existing=true,Shared=true,Landmark=true,Unknown=true}
    assert(sources[r.Source],'Invalid location source')
    if r.Confidence~='High' or r.Source=='Unknown' then
        assert(r.KeywordPath=='' and r.Country=='' and r.State=='' and r.City=='' and r.Sublocation=='','Uncertain location must not propose changes')
        return t,nil
    end
    if r.Source=='GPS' then assert(tonumber(o.Latitude) and tonumber(o.Longitude),'GPS evidence absent') end
    if r.Source=='Shared' then
        assert(o.Latitude=='' and o.Longitude=='' and manifest.LocationContextMode and manifest.LocationContextMode.Value=='shared' and manifest.SharedLocalityForMissingGPS.Value~='','Shared locality unavailable')
    end
    if r.Source=='Existing' then
        local known=false
        for k,v in pairs(old) do if v~='' then known=true end end
        for path in pairs(current) do if path:match('^~WHERE|') then known=true end end
        assert(known,'Existing location evidence absent')
    end
    for _,k in ipairs(M.fields) do
        local v=r[columns[k]]
        assert(#v<=160 and not v:find('[%c]'),'Invalid location text')
        if t[k]~='' and v~='' and t[k]~=v then return old,nil end
        if t[k]=='' then t[k]=v end
    end
    local path=r.KeywordPath
    if path=='' then return t,nil end
    assert(#path<=512 and path:match('^~WHERE|[^|]+') and not path:find('[%c]') and not path:find('||',1,true) and path:sub(-1)~='|','Invalid geographic path')
    assert(exact['~WHERE'] and exported['~WHERE'],'Existing geographic root required')
    local country=path:match('^~WHERE|([^|]+)'):lower()
    assert(not ({['uk']=true,['england']=true,['scotland']=true,['wales']=true,['northern ireland']=true,['usa']=true})[country],'Use canonical sovereign-country geography')
    local prefix='~WHERE'
    local depth=0
    for part in path:sub(8):gmatch('[^|]+') do
        depth=depth+1
        assert(#part<=100 and part:sub(1,1)~='~' and part==part:match('^%s*(.-)%s*$'),'Invalid geographic path component')
        local nextPath=prefix..'|'..part
        assert((exact[nextPath]~=nil)==(exported[nextPath]~=nil),'Geographic hierarchy changed since export')
        if not exact[nextPath] then
            for candidate,k in pairs(exact) do
                if candidate:match('^(.*)|[^|]+$')==prefix then
                    assert(k:getName():lower()~=part:lower(),'Geographic case conflict')
                    for _,alias in ipairs(k:getSynonyms() or {}) do assert(alias:lower()~=part:lower(),'Geographic synonym conflict') end
                end
            end
        end
        prefix=nextPath
    end
    assert(depth>=1 and depth<=8 and prefix==path,'Invalid geographic depth')
    for existing in pairs(current) do
        if existing:match('^~WHERE|') and existing~=path and path:sub(1,#existing+1)~=existing..'|' and existing:sub(1,#path+1)~=path..'|' then return old,nil end
    end
    return t,path
end
-- Review defaults are suggestions, not automatic geocoding. UK paths have
-- an extra constituent-country level. Elsewhere hierarchy depth varies.
-- Preserve a pre-existing lower-level value only when the higher levels agree.
function M.reviewDefaults(path, prior)
    local parts={}
    for part in path:gmatch('[^|]+') do parts[#parts+1]=part end
    assert(parts[1]=='~WHERE' and #parts>=2,'Invalid geographic proposal')
    local out={}
    for _,k in ipairs(M.fields) do out[k]='' end
    out.country=parts[2]
    local first=3
    if parts[2]=='United Kingdom' and
        ({England=true,Scotland=true,Wales=true,['Northern Ireland']=true})[parts[3]] then
        first=4
        -- With no county or locality, the constituent country is useful.
        if not parts[first] then out.state=parts[3] end
    end
    if parts[first] then out.state=parts[first] end
    if parts[first+1] then out.city=parts[first+1] end
    if parts[first+2] then out.location=table.concat(parts,' / ',first+2) end
    -- A keyword path may omit finer levels. Keep existing values only if
    -- all explicitly proposed higher levels match the native metadata.
    local consistent=true
    for _,k in ipairs(M.fields) do
        local old=prior[k] or ''
        if out[k]~='' then
            if old~=out[k] then consistent=false end
        elseif consistent then
            out[k]=old
        end
    end
    return out
end
function M.write(p,t)
    for _,k in ipairs(M.fields) do
        if t[k]~='' and (p:getFormattedMetadata(M.sdkKey(k)) or '')=='' then p:setRawMetadata(M.sdkKey(k),t[k]) end
    end
end
return M
