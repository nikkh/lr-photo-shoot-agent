local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local M={}
local function enc(v) return (tostring(v or ''):gsub('[^%w_.%-]',function(c) return string.format('%%%02X',c:byte()) end)) end
local function dec(v) return (v:gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end)) end
local fields={'id','name','country','admin1','admin2','latitude','longitude','km','feature'}
local function fingerprint(path)
    local a=Files.fileAttributes(path)
    if not a or not a.fileSize or not a.fileModificationDate then return nil end
    return 'geo-cache-1|'..enc(path)..'|'..tostring(a.fileSize)..'|'..tostring(a.fileModificationDate)
end
function M.load(path)
    local signature=fingerprint(path)
    local cache={}
    if not signature or prefs.geoCacheSignature~=signature or type(prefs.geoCacheData)~='string' then return cache,signature end
    for line in prefs.geoCacheData:gmatch('[^\n]+') do
        local cols={}
        for v in (line..'|'):gmatch('(.-)|') do cols[#cols+1]=dec(v) end
        if cols[1] and cols[1]:match('^-?%d+%.%d+,-?%d+%.%d+$') then
            if cols[2]=='none' and #cols==2 then cache[cols[1]]={}
            elseif cols[2]=='best' and #cols==2+#fields then
                local b={}
                for i,k in ipairs(fields) do b[k]=cols[i+2] end
                b.km=tonumber(b.km); b.latitude=tonumber(b.latitude); b.longitude=tonumber(b.longitude)
                if b.km and b.km>=0 and b.km<=25 and b.latitude and b.longitude and b.id:match('^%d+$') then cache[cols[1]]={best=b} end
            end
        end
    end
    return cache,signature
end
function M.save(path,signature,cache,found)
    if not signature or fingerprint(path)~=signature then return end
    local rows,seen={},{}
    local function add(key,p)
        if seen[key] or #rows>=2000 then return end
        seen[key]=true
        local cols={enc(key),p.best and 'best' or 'none'}
        if p.best then for _,k in ipairs(fields) do cols[#cols+1]=enc(p.best[k]) end end
        rows[#rows+1]=table.concat(cols,'|')
    end
    for key,p in pairs(found) do add(key,p) end
    for key,p in pairs(cache) do add(key,p) end
    prefs.geoCacheData=table.concat(rows,'\n')
    prefs.geoCacheSignature=signature
end
function M.clear() prefs.geoCacheSignature=nil; prefs.geoCacheData=nil end
return M
