-- Presentation only. Keep original reasons intact for grouping and recovery.
local policy=dofile(import('LrPathUtils').child(_PLUGIN.path,'GeoQualityPolicy.lua'))
local M={}
local function leaf(path)
    return (path or ''):match('([^|]+)$') or ''
end
local function assignedPath(p)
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
    return policy.deepest(paths)
end
local function location(p)
    local function prop(k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
    local actual=policy.coordinate(p:getRawMetadata('gps'))
    if not actual or actual~=prop('gpsAssigned') or prop('gpsStatus')~='Approximate GPS' then return end
    local label=leaf(prop('gpsEvidence'):match('^(.-) / ') or prop('gpsEvidence'))
    if not label:match('%S') then return end
    local path,conflict=assignedPath(p)
    if conflict then return end
    local town=leaf(path)
    if town~='' and not label:lower():find(town:lower(),1,true) then label=label..', '..town end
    return label
end
-- Older reviews carry a locality hint in prose. Never treat that hint as
-- a fresh lookup, a keyword assignment or permission to edit the photo.
local function candidate(reason)
    local hint=reason:match('GPS locality candidate ([^;%.]+)')
        or reason:match('GPS nearest%-settlement candidate ([^;%.]+)')
        or reason:match('GPS nearest settlement (.-) differs from')
        or reason:match('GPS candidate (.-) and ')
        or reason:match('GPS candidate ([^;%.]+)')
    if not hint then return end
    hint=hint:gsub('^is ',''):gsub('%s+$','')
    if #hint>0 and #hint<=55 and not hint:find('[:|%c]') and not hint:match('^and ') then return hint end
end
function M.context(p,r)
    local path,conflict=assignedPath(p)
    local keyword=leaf(path)
    local native=''
    for _,key in ipairs({'location','city','stateProvince','country'}) do
        local value=p:getFormattedMetadata(key)
        if value and value:match('%S') then native=value;break end
    end
    local gps=policy.coordinate(p:getRawMetadata('gps'))
    local previous=p:getPropertyForPlugin(_PLUGIN,'gpsAssigned') or ''
    local status=p:getPropertyForPlugin(_PLUGIN,'gpsStatus')
    local hint=gps and previous=='' and status~='Manually adjusted' and status~='Approximate GPS' and candidate(r.reason or '')
    local current=conflict and 'Multiple location keywords' or keyword~='' and 'Keyword — '..keyword or 'No location keyword'
    if native~='' and native~=keyword then current=current..'   ·   Lightroom — '..native end
    local evidence=hint and 'Earlier GPS suggestion — '..hint or (gps and 'GPS recorded' or 'No GPS recorded')
    local place=keyword~='' and keyword or native
    local question
    if conflict then question='Which location keyword is correct?'
    elseif place~='' then question='Was this photo taken in '..place..'?'
    elseif gps then question='GPS recorded. Which place is this?'
    else question='No location recorded. Where was this taken?' end
    return question,current..'\n'..evidence
end
function M.plantIdentification(r)
    -- Keep existing open Waxwing records readable alongside the general plant issue key.
    return r.category=='Subject identification' and r.proposed=='' and r.incorrect==''
        and (r.key:match('^identification%.plant%.[%w_.:%-]+$')~=nil or r.key=='identification.waxwing-food-plant')
end
function M.identificationReason(r)
    if r.key:match('^legacy%-') or r.proposed~='' or r.incorrect~='' then return end
    if r.category~='Subject identification' and r.category~='Species identification'
        and r.category~='Species' and r.category~='Identification' then return end
    local reason=(r.reason or ''):gsub('%s+',' '):match('^%s*(.-)%s*$')
    if reason~='' and #reason<=220 then return reason end
end
function M.question(p,r)
    if M.plantIdentification(r) then return 'Which plant is shown?' end
    if r.key:match('^gps%-repeated') or (r.reason or ''):lower():find('identical gps coordinates',1,true) then
        local place=location(p)
        if place then return 'Was this photo taken at '..place..'?' end
        return (M.context(p,r))
    end
    local old,new=leaf(r.incorrect),leaf(r.proposed)
    if not (r.proposed..r.incorrect):find('[\r\n]') then
        if old~='' and new~='' and old~=new then return 'Replace “'..old..'” with “'..new..'”?' end
        if old~='' then return 'Does “'..old..'” describe this photo?' end
        if new~='' then return 'Does “'..new..'” describe this photo?' end
    end
    if M.isLocation(r) or r.key:match('^geo') or r.key:match('^location') then return (M.context(p,r)) end
    if r.key:match('^species') then return 'Which species is shown?' end
    return 'Check this photo — '..r.category
end
function M.isLocation(r)
    if r.key:match('^legacy%-') or (r.proposed..r.incorrect):find('[\r\n]') then return false end
    return r.category=='Location' or r.key:match('^gps%-') or r.key:match('^geo[%.%-]') or r.key:match('^geographic%-') or r.key:match('^location%-')
        or r.proposed:match('^~WHERE|') or r.incorrect:match('^~WHERE|')
end
-- A named replacement must still describe the live, unambiguous keyword.
function M.replacement(p,r)
    if not M.isLocation(r) or not r.incorrect:match('^~WHERE|') or not r.proposed:match('^~WHERE|') then return end
    local old,new=leaf(r.incorrect),leaf(r.proposed)
    if old=='' or new=='' or old:lower()==new:lower() or assignedPath(p)~=r.incorrect then return end
    return {old=old,new=new}
end
function M.localityDefault(path,reason)
    local nation,name=path:match('^~WHERE|United Kingdom|([^|]+)|([^|]+)$')
    if nation and ({England=true,Scotland=true,Wales=true,['Northern Ireland']=true})[nation]
        and name==candidate(reason or '') then return nation,name end
end
-- Only offer named replacements for a single, directly assigned species path.
function M.species(p,r)
    if r.status~='Open' or r.key:match('^legacy%-') or M.isLocation(r) then return end
    if not (r.category=='Identification' or r.category=='Species identification' or r.category=='Species' or r.key:match('^species')) then return end
    local parent,old=r.incorrect:match('^(.*)|([^|]+)$')
    local target,new=r.proposed:match('^(.*)|([^|]+)$')
    if not parent or target~=parent or old:lower()==new:lower() or (r.incorrect..r.proposed):find('[%c]') then return end
    local family=parent:match('^~WHAT|~Living Things|([^|]+)')
    if family~='~Animals' and family~='~Plants' and family~='~Fungi' then return end
    if old:sub(1,1)=='~' or new:sub(1,1)=='~' then return end
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        if k:getName()==old then
            local path,cur=old,k:getParent()
            while cur do path=cur:getName()..'|'..path;cur=cur:getParent() end
            if path==r.incorrect then return {old=old,new=new,parent=parent} end
        end
    end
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
