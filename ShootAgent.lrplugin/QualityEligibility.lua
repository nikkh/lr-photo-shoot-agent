local M={}
function M.ready(p)
    return p:getRawMetadata('isVideo')~=true and p:getRawMetadata('pickStatus')==1 and p:getRawMetadata('colorNameForLabel')=='green'
end
return M
