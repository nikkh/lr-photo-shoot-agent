-- GeoNames tab-separated country extracts or allCountries.txt.
-- Nearest populated place is a candidate, NOT an administrative boundary test.
local M={}
-- Only the first twelve GeoNames columns are needed for a candidate.
local candidateFields='^([^\t]*)\t([^\t]*)\t[^\t]*\t[^\t]*\t([^\t]*)\t([^\t]*)\tP\t([^\t]*)\t([^\t]*)\t[^\t]*\t([^\t]*)\t([^\t]*)'
local latitudeRadius=25/6371*180/math.pi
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
        local key=math.floor(p.latitude*4)
        buckets[key]=buckets[key] or {}
        buckets[key][#buckets[key]+1]=p
        end
    end
    if not next(buckets) then return unique end
    local f=assert(io.open(path,'rb'),'Cannot open GeoNames data')
    local count=0
    for line in f:lines() do
        local id,name,latitude,longitude,feature,country,admin1,admin2=line:match(candidateFields)
        local lat,lon=tonumber(latitude),tonumber(longitude)
        if lat and lon and math.abs(lat)<=90 and math.abs(lon)<=180 and feature~='PPLX' and feature~='PPLQ' then
            local bucket=math.floor(lat*4)
            for b=bucket-1,bucket+1 do
                local targets=buckets[b]
                if targets then
                    for _,p in ipairs(targets) do
                        if math.abs(p.latitude-lat)<=latitudeRadius+1e-10 then
                            local km=distance(p.latitude,p.longitude,lat,lon)
                            if km<=25 and (not p.best or km<p.best.km) then
                                p.best={id=id,name=name,country=country,admin1=admin1,admin2=admin2,
                                    latitude=lat,longitude=lon,km=km,feature=feature}
                            end
                        end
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
