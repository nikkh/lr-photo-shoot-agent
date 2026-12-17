local M={}
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local geo,policy,ready=mod('GeoQuality'),mod('GeoQualityPolicy'),mod('QualityEligibility').ready
local issues,location=mod('ReviewIssues'),mod('Location')
M.header={'PhotoID','Filename','CaptureISO','Ready','LocationPath','AssignedLocations','GPSStatus','CoordinatesLatLon','CoordinatePhotos','CoordinateLocations','Evidence','PreviousPhotoID','PreviousSeconds','NextPhotoID','NextSeconds','Title','Caption','SubjectKeywords','Country','State','City','Sublocation','ReviewStatus','ReviewReasons','LocationReviewEvidence','StoredGPSStatus','GPSEvidence','Batch'}
local function prop(p,k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
local function info(p,k) return p:getFormattedMetadata(k) or '' end
local function list(t) table.sort(t);return table.concat(t,'\n') end
local function split(paths)
    local where,what={},{}
    for path in pairs(paths) do
        if path:match('^~WHERE|') then where[#where+1]=path
        elseif path:match('^~WHAT|') then what[#what+1]=path end
    end
    return list(where),list(what)
end
local function review(p,paths,path)
    local raw=issues.read(p)
    if raw=='' then return prop(p,'reviewStatus')=='Review required' and 'Summary only' or '' end
    local ok,items=pcall(issues.unpack,raw)
    if not ok then return 'Unreadable ledger' end
    local out={}
    for _,r in ipairs(items) do
        if r.status=='Open' and r.proposed:match('^~WHERE|') then
            local target=r.proposed
            local state='Inspect'
            if path and r.incorrect:match('^~WHERE|') and not r.key:match('^legacy%-') and not (target..r.incorrect):find('[\r\n]') then
                if paths[r.incorrect] or path:sub(1,#r.incorrect+1)==r.incorrect..'|' then state='Old location remains'
                elseif path==target then state='Proposed path present'
                elseif path:sub(1,#target+1)==target..'|' then state='More specific path present' end
            end
            out[#out+1]=r.key..' / '..state..' / '..r.incorrect..' -> '..target
        end
    end
    return list(out)
end
local function clock(s)
    local day,h,m,sec,zone=s:match('^(%d%d%d%d%-%d%d%-%d%d)[T ](%d%d):(%d%d):(%d%d)(.*)$')
    if not day or tonumber(h)>23 or tonumber(m)>59 or tonumber(sec)>59 then return end
    zone=zone:gsub('^%.%d+','')
    if zone~='' and zone~='Z' and not zone:match('^[+-]%d%d:?%d%d$') then return end
    return day..zone,tonumber(h)*3600+tonumber(m)*60+tonumber(sec)
end
local function link(rows,start,stop,step,col)
    local prior
    for i=start,stop,step do
        local r=rows[i]
        if prior and prior.group==r.group and math.abs(prior.time-r.time)<=1800 then
            r[col]=prior[1];r[col+1]=math.abs(prior.time-r.time)
        end
        if r[11]=='Candidate' and r.group then prior=r end
    end
end
function M.scan(cat,tick)
    local photos,refs=cat:getAllPhotos(),geo.references(cat)
    local rows,points={},{}
    local missing=0
    for i,p in ipairs(photos) do
        if i%50==1 then tick(i,#photos) end
        if p:getRawMetadata('isVideo')~=true then
            local paths=geo.paths(p)
            local path,conflict=policy.deepest(paths)
            local where,what=split(paths)
            local gps=p:getRawMetadata('gps')
            local coord=policy.coordinate(gps) or ''
            local saved=prop(p,'gpsStatus')
            local status=policy.status(gps,prop(p,'gpsAssigned'),saved,path,conflict,refs[path])
            local active=ready(p)
            if active and coord=='' then missing=missing+1 end
            if coord~='' then
                local pt=points[coord] or {count=0,paths={},n=0}
                points[coord]=pt;pt.count=pt.count+1
                if conflict then pt.conflict=true end
                if status=='Approximate GPS' then pt.approx=true end
                if path and not pt.paths[path] then pt.paths[path]=true;pt.n=pt.n+1 end
            end
            local iso=tostring(p:getRawMetadata('dateTimeOriginalISO8601') or '')
            local day,time=clock(iso)
            local loc=location.read(p)
            local row={tostring(p.localIdentifier),info(p,'fileName'),iso,active and 'Yes' or 'No',path or (conflict and '[Conflict]' or '[No path]'),where,status,coord,0,0,'','','','','',info(p,'title'),info(p,'caption'),what,loc.country,loc.state,loc.city,loc.location,prop(p,'reviewStatus'),prop(p,'reviewReasons'),review(p,paths,path),saved,prop(p,'gpsEvidence'),prop(p,'classifiedBatch')}
            row.time=time
            row.group=path and day and path..'\0'..day
            row.invalid=gps~=nil and coord==''
            rows[#rows+1]=row
        end
    end
    local suspect=0
    for _,r in ipairs(rows) do
        local pt=points[r[8]]
        if pt then r[9]=pt.count;r[10]=pt.n end
        if not pt then r[11]=r.invalid and 'Invalid GPS' or 'Missing'
        elseif pt.n>1 or pt.conflict then r[11]='Check shared or conflicting location';suspect=suspect+1
        elseif r[7]~='Existing GPS' or pt.approx then r[11]='Adjusted or approximate'
        elseif r[8]=='0.000000,0.000000' or r[24]:lower():find('identical gps',1,true) then r[11]='Check coordinates'
        elseif r[4]~='Yes' or not r.group or r[23]=='Review required' then r[11]='Context only'
        else r[11]='Candidate' end
    end
    table.sort(rows,function(a,b)
        if (a.group or '')~=(b.group or '') then return (a.group or '')<(b.group or '') end
        if a.time~=b.time then return (a.time or -1)<(b.time or -1) end
        return a[1]<b[1]
    end)
    link(rows,1,#rows,1,12);link(rows,#rows,1,-1,14)
    return rows,missing,suspect
end
return M
