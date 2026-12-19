local M={}
function M.readyMetadata(isVideo,pickStatus,colour)
    return isVideo~=true and pickStatus==1 and colour=='green'
end
function M.ready(p)
    return M.readyMetadata(p:getRawMetadata('isVideo'),p:getRawMetadata('pickStatus'),p:getRawMetadata('colorNameForLabel'))
end
return M
