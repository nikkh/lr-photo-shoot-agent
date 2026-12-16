local M={}
local Paths=import 'LrPathUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local policy=dofile(Paths.child(_PLUGIN.path,'GeoQualityPolicy.lua'))
M.fields={'gpsStatus','gpsEvidence','gpsAssigned','geoQuality','opportunityAcknowledged','opportunityStatus'}
function M.references(catalog)
    local all=prefs.geoQualityReferences or {}
    return all[catalog:getPath()] or {}
end
function M.paths(p)
    local out={}
    local function path(k) local parent=k:getParent(); return parent and path(parent)..'|'..k:getName() or k:getName() end
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        if k:getAttributes().keywordType~='person' then out[path(k)]=true end
    end
    return out
end
function M.candidate(p,refs)
    local path,conflict=policy.deepest(M.paths(p))
    local ref=path and refs[path]
    local status,quality=policy.status(p:getRawMetadata('gps'),p:getPropertyForPlugin(_PLUGIN,'gpsAssigned'),p:getPropertyForPlugin(_PLUGIN,'gpsStatus'),path,conflict,ref)
    return status,quality,path,ref
end
local function write(p,k,v)
    if (p:getPropertyForPlugin(_PLUGIN,k) or '')~=v then p:setPropertyForPlugin(_PLUGIN,k,v) end
end
function M.refresh(p,refs)
    local status,quality,path,ref=M.candidate(p,refs)
    write(p,'gpsStatus',status); write(p,'geoQuality',quality)
    if status=='Missing GPS - Resolvable' then write(p,'gpsEvidence',path..' — '..ref.source)
    elseif status=='Missing GPS - Unresolved' then write(p,'gpsEvidence',path or (quality=='conflict' and 'Conflicting geographic paths' or 'No geographic path'))
    elseif status=='Manually adjusted' then write(p,'gpsEvidence','Native position differs from assigned reference')
    elseif status=='Existing GPS' then write(p,'gpsEvidence','Native GPS; not assigned by plugin') end
    if status:match('^Missing') then write(p,'gpsAssigned','') end
    local pair=policy.ratingPair(p:getPropertyForPlugin(_PLUGIN,'aiRating'),p:getRawMetadata('rating'))
    local acknowledged=p:getPropertyForPlugin(_PLUGIN,'opportunityAcknowledged') or ''
    write(p,'opportunityStatus',pair and (pair==acknowledged and 'Acknowledged' or 'Candidate') or 'None')
end
return M
