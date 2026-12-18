-- Presentation only. Keep original reasons intact for grouping and recovery.
local policy=dofile(import('LrPathUtils').child(_PLUGIN.path,'GeoQualityPolicy.lua'))
local M={}
local function leaf(path)
    return (path or ''):match('([^|]+)$') or ''
end
local function location(p)
    local function prop(k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
    local actual=policy.coordinate(p:getRawMetadata('gps'))
    if not actual or actual~=prop('gpsAssigned') or prop('gpsStatus')~='Approximate GPS' then return end
    local label=leaf(prop('gpsEvidence'):match('^(.-) / ') or prop('gpsEvidence'))
    if not label:match('%S') then return end
    local paths={}
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        local path=k:getName()
        local parent=k:getParent()
        while parent do
            path=parent:getName()..'|'..path
            parent=parent:getParent()
        end
        paths[path]=true
    end
    local path,conflict=policy.deepest(paths)
    if conflict then return end
    local town=leaf(path)
    if town~='' and not label:lower():find(town:lower(),1,true) then label=label..', '..town end
    return label
end
function M.question(p,r)
    if r.key:match('^gps%-repeated') or (r.reason or ''):lower():find('identical gps coordinates',1,true) then
        local place=location(p)
        if place then return 'Was this photo taken at '..place..'?' end
        return 'Is the location in Lightroom correct?'
    end
    local old,new=leaf(r.incorrect),leaf(r.proposed)
    if not (r.proposed..r.incorrect):find('[\r\n]') then
        if old~='' and new~='' and old~=new then return 'Replace “'..old..'” with “'..new..'”?' end
        if old~='' then return 'Does “'..old..'” describe this photo?' end
        if new~='' then return 'Does “'..new..'” describe this photo?' end
    end
    if r.key:match('^geo') or r.key:match('^location') then return 'Is the location in Lightroom correct?' end
    if r.key:match('^species') then return 'Which species is shown?' end
    return 'Check this photo — '..r.category
end
function M.isLocation(r)
    if r.key:match('^legacy%-') or (r.proposed..r.incorrect):find('[\r\n]') then return false end
    return r.category=='Location' or r.key:match('^gps%-') or r.key:match('^geo%-') or r.key:match('^location%-')
        or r.proposed:match('^~WHERE|') or r.incorrect:match('^~WHERE|')
end
function M.quickLocation(p,r)
    if r.key:match('^gps%-repeated') and r.proposed=='' and r.incorrect=='' and location(p) then
        return M.question(p,r)
    end
end
function M.guidance(r)
    if r.proposed~='' or r.incorrect~='' then return 'Check the keywords before confirming any changes.' end
    return 'If everything is correct, mark the issue as resolved. This leaves the photo and its keywords unchanged.'
end
function M.details(p,r)
    local gps=policy.coordinate(p:getRawMetadata('gps'))
    local evidence=p:getPropertyForPlugin(_PLUGIN,'gpsEvidence') or ''
    return r.reason..(gps and '\n\nCurrent GPS — '..gps or '')..
        (evidence~='' and '\nRecorded estimate — '..evidence or '')
end
return M
