local M={}
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local geo,policy,ready=mod('GeoQuality'),mod('GeoQualityPolicy'),mod('QualityEligibility').ready
local ledger,review,location=mod('ReviewIssues'),mod('Review'),mod('Location')
local function keys(t)
    local a={}
    for k in pairs(t) do a[#a+1]=k end
    table.sort(a)
    return a
end
local function prop(p,k) return p:getPropertyForPlugin(_PLUGIN,k) or '' end
local function join(t) return table.concat(keys(t),'\n') end
local function relevant(paths)
    local out={}
    for path in pairs(paths) do
        if path:match('^~WHAT|') or path:match('^~ATTRIBUTE|') or path:match('^~WHERE|') or path:match('^~PHOTOGRAPHY|~Genre|') then out[path]=true end
    end
    return join(out)
end
local function group(t,key,id)
    local g=t[key] or {ids={},n=0}
    t[key]=g
    if not g.ids[id] then g.ids[id]=true; g.n=g.n+1 end
    return g
end
local function number(t,prefix)
    for i,k in ipairs(keys(t)) do t[k].code=prefix..string.format('%04d',i) end
end
local function capture(p,paths,rows,exact,similar,bulk)
    local saved={}
    for _,k in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','classifiedBatch'}) do saved[k]=prop(p,k) end
    if saved.reviewStatus~='Review required' and ledger.read(p)=='' then return false end
    local ok,records=import('LrTasks').pcall(ledger.load,p,saved)
    local open={}
    if ok then for _,r in ipairs(records) do if r.status=='Open' then open[#open+1]=r end end end
    if not ok or (#open==0 and saved.reviewStatus=='Review required') then
        local r=ledger.legacy('legacy-summary',saved.reviewCategories,saved.reviewReasons,saved.proposedKeywords,saved.classifiedBatch)
        r.warning=ok and 'Review status without open issue' or 'Unreadable ledger'
        open={r}
    end
    if #open==0 then return false end
    local id=tostring(p.localIdentifier)
    local pick=p:getRawMetadata('pickStatus')
    local active=pick~=-1 and saved.reviewStatus=='Review required'
    local current=relevant(paths)
    local loc=location.read(p)
    local function present(k) if k=='' or k:find('[\r\n]') then return '' end; return paths[k] and 'Yes' or 'No' end
    for _,r in ipairs(open) do
        local legacy=r.key:match('^legacy%-')
        local warning=r.warning or (legacy and 'Legacy summary' or '')
        local add,remove=present(r.proposed),present(r.incorrect)
        local key=table.concat({r.category,r.reason,r.proposed,r.incorrect,add,remove,warning},'\0')
        if r.proposed=='' or legacy or not active then key=key..'\0'..id..'\0'..r.key end
        local leaf=r.proposed:match('([^|]+)$')
        local related=active and leaf and not r.proposed:find('[\r\n]') and leaf:lower():gsub('%s+',' '):match('^%s*(.-)%s*$')
        local eligible=active and not r.warning and review.sharedEligible(r)
        local row={id,p:getFormattedMetadata('fileName') or '',pick or '',saved.reviewStatus,active and 'Yes' or 'No',
            r.key,r.category,r.reason,r.proposed,r.incorrect,add,remove,current,p:getFormattedMetadata('title') or '',
            p:getFormattedMetadata('caption') or '',loc.country,loc.state,loc.city,loc.location,r.lastBatch,warning}
        row.exact=group(exact,key,id)
        if related and related~='' then row.related=group(similar,related,id) end
        if eligible then row.bulk=group(bulk,r.proposed,id) end
        rows[#rows+1]=row
    end
    return active
end
local function evidence(g)
    local points=keys(g.coords)
    if #points==0 then return '', '', '' end
    local ys,xs={},{}
    for i,k in ipairs(points) do
        local p=g.coords[k]; ys[i]=p.latitude; xs[i]=p.longitude
    end
    table.sort(ys); table.sort(xs)
    local mid=math.ceil(#points/2)
    local y,x=ys[mid],xs[mid]
    local max=0
    for _,k in ipairs(points) do
        local p=g.coords[k]
        local a=math.sin(math.rad(p.latitude-y)/2)^2+math.cos(math.rad(y))*math.cos(math.rad(p.latitude))*math.sin(math.rad(p.longitude-x)/2)^2
        max=math.max(max,12742*math.asin(math.sqrt(math.min(1,a))))
    end
    return y,x,string.format('%.3f',max)
end
function M.scan(cat,tick)
    local photos=cat:getAllPhotos()
    local refs=geo.references(cat)
    local areas,rows,exact,similar,bulk={},{},{},{},{}
    local missing,active=0,0
    for i,p in ipairs(photos) do
        if i%50==1 then tick(i,#photos) end
        local paths=geo.paths(p)
        if capture(p,paths,rows,exact,similar,bulk) then active=active+1 end
        if ready(p) then
            local path,conflict=policy.deepest(paths)
            local label=path or (conflict and '[Conflicting paths]' or '[No location path]')
            local g=areas[label] or {n=0,coords={},known=0,approx=0,manual=0,invalid=0,ref=path and refs[path]}
            areas[label]=g
            local gps=p:getRawMetadata('gps')
            local status=policy.status(gps,prop(p,'gpsAssigned'),prop(p,'gpsStatus'),path,conflict,g.ref)
            if status:match('^Missing') then
                g.n=g.n+1; missing=missing+1; g.status=status
                if gps~=nil then g.invalid=g.invalid+1 end
            elseif status=='Approximate GPS' then g.approx=g.approx+1
            elseif status=='Manually adjusted' then g.manual=g.manual+1
            elseif path then g.known=g.known+1;g.coords[policy.coordinate(gps)]=gps end
        end
    end
    number(exact,'D'); number(similar,'S'); number(bulk,'B')
    for _,r in ipairs(rows) do
        for _,k in ipairs({'exact','related','bulk'}) do
            r[#r+1]=r[k] and r[k].code or ''
            r[#r+1]=r[k] and r[k].n or 0
        end
    end
    table.sort(rows,function(a,b)
        if a[5]~=b[5] then return a[5]>b[5] end
        if a[27]~=b[27] then return a[27]>b[27] end
        if a[23]~=b[23] then return a[23]>b[23] end
        return a[26]..a[22]..a[1]..a[6]<b[26]..b[22]..b[1]..b[6]
    end)
    local gpsRows={}
    for name,g in pairs(areas) do
        if g.n>0 then
            local y,x,r=evidence(g)
            local ref=type(g.ref)=='table' and g.ref or {}
            gpsRows[#gpsRows+1]={name,g.n,g.status,g.known,#keys(g.coords),y,x,r,g.approx,g.manual,
                ref.latitude or '',ref.longitude or '',ref.radiusKm or '',ref.source or '',g.invalid}
        end
    end
    table.sort(gpsRows,function(a,b) if a[2]==b[2] then return a[1]<b[1] end;return a[2]>b[2] end)
    return gpsRows,rows,missing,active
end
M.gps={'LocationPath','MissingPhotos','CalculatedStatus','ExistingGPSPhotos','DistinctCoordinates','MedianLatitude','MedianLongitude','MaxDistanceKm','ExcludedApproximate','ExcludedAdjusted','ReferenceLatitude','ReferenceLongitude','ReferenceRadiusKm','ReferenceSource','InvalidGPS'}
M.review={'PhotoID','Filename','Pick','ReviewStatus','InQueueByRule','IssueKey','Category','Reason','ProposedKeyword','IncorrectKeyword','ProposedAssigned','IncorrectAssigned','CurrentKeywords','Title','Caption','Country','State','City','Sublocation','Batch','Warning','ExactGroup','ExactPhotos','SimilarGroup','SimilarPhotos','SharedActionGroup','SharedActionPhotos'}
function M.csv(row,n)
    assert(#row==n,'Unexpected column count')
    local out={}
    for i=1,n do
        local s=tostring(row[i])
        if s:match('^%s*[=+@%-]') and not tonumber(s) then s="'"..s end
        out[i]='"'..s:gsub('"','""')..'"'
    end
    return table.concat(out,',')..'\r\n'
end
return M
