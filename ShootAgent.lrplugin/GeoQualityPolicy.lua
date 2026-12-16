local M={}
function M.coordinate(g)
    if type(g)~='table' then return nil end
    local a,b=g.latitude,g.longitude
    if type(a)~='number' or type(b)~='number' or a~=a or b~=b or math.abs(a)>90 or math.abs(b)>180 then return nil end
    return string.format('%.6f,%.6f',a,b)
end
function M.decode(s)
    local a,b=tostring(s or ''):match('^([%-%.%d]+),([%-%.%d]+)$')
    local g={latitude=tonumber(a),longitude=tonumber(b)}
    if M.coordinate(g) then return g end
end
function M.deepest(paths)
    local best
    for path in pairs(paths) do
        if path:match('^~WHERE|[^|]+') then
            if not best or path:sub(1,#best+1)==best..'|' then best=path
            elseif best~=path and best:sub(1,#path+1)~=path..'|' then return nil,'conflict' end
        end
    end
    return best
end
function M.reference(ref)
    if type(ref)~='table' or type(ref.radiusKm)~='number' or ref.radiusKm~=ref.radiusKm or ref.radiusKm<=0 or ref.radiusKm>3 or type(ref.source)~='string' or not ref.source:match('%S') then return nil end
    return M.coordinate(ref)
end
function M.status(gps,assigned,previous,path,conflict,reference)
    local actual=M.coordinate(gps)
    local quality=conflict and 'conflict' or 'consistent'
    if actual then
        if assigned and assigned~='' then
            if actual==assigned then return 'Approximate GPS',quality end
            return 'Manually adjusted',quality
        end
        if previous=='Manually adjusted' then return previous,quality end
        return 'Existing GPS',quality
    end
    if not conflict and path and M.reference(reference) then return 'Missing GPS - Resolvable',quality end
    return 'Missing GPS - Unresolved',quality
end
function M.ratingPair(ai,native)
    local a,n=tonumber(ai),tonumber(native)
    if not a or not n or a<1 or a>5 or n<0 or n>5 or a%1~=0 or n%1~=0 then return nil end
    if a-n>=2 then return a..':'..n end
end
return M
