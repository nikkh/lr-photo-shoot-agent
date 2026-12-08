-- GeoNames tab-separated country extracts or allCountries.txt.
-- Nearest populated place is a candidate, NOT an administrative boundary test.
local M={}
local function split(line)
    local t={}
    for field in (line..'\t'):gmatch('(.-)\t') do t[#t+1]=field end
    return t
end
local function distance(a,b,c,d)
    local rad=math.pi/180
    local x=math.sin((c-a)*rad/2)^2+math.cos(a*rad)*math.cos(c*rad)*math.sin((d-b)*rad/2)^2
    return 6371*2*math.asin(math.sqrt(math.min(1,math.max(0,x))))
end
function M.lookup(path,points,yieldFn,cache)
    local unique={}
    for _,p in ipairs(points) do
        assert(type(p.latitude)=='number' and type(p.longitude)=='number' and math.abs(p.latitude)<=90 and math.abs(p.longitude)<=180,'Invalid GPS')
        local key=string.format('%.6f,%.6f',p.latitude,p.longitude)
        if not unique[key] then unique[key]={latitude=p.latitude,longitude=p.longitude} end
        p.lookupKey=key
    end
    local buckets={}
    for key,p in pairs(unique) do
        if cache and cache[key] then p.best=cache[key].best; p.cached=true end
        if not p.cached then
        local key=math.floor(p.latitude)
        buckets[key]=buckets[key] or {}
        buckets[key][#buckets[key]+1]=p
        end
    end
    if not next(buckets) then return unique end
    local f=assert(io.open(path,'rb'),'Cannot open GeoNames data')
    local count=0
    for line in f:lines() do
        local r=split(line)
        local lat,lon=tonumber(r[5]),tonumber(r[6])
        if r[7]=='P' and lat and lon and math.abs(lat)<=90 and math.abs(lon)<=180 and r[8]~='PPLX' and r[8]~='PPLQ' then
            local bucket=math.floor(lat)
            for b=bucket-1,bucket+1 do
                for _,p in ipairs(buckets[b] or {}) do
                    local km=distance(p.latitude,p.longitude,lat,lon)
                    if km<=25 and (not p.best or km<p.best.km) then
                        p.best={id=r[1],name=r[2],country=r[9],admin1=r[11],admin2=r[12],latitude=lat,longitude=lon,km=km,feature=r[8]}
                    end
                end
            end
        end
        count=count+1
        if yieldFn and count%5000==0 then yieldFn() end
    end
    f:close()
    assert(count>0,'Empty GeoNames file')
    return unique
end
return M
