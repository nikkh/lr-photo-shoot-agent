local M={}
M.fields={'imageColour','backgroundColour','secondaryColour'}
M.header='PhotoID,PhotoUUID,BatchID,ImageColour,BackgroundColour,SecondaryColour'
M.values={'Green','Blue','Brown','Yellow','Orange','Red','Pink','Purple','White','Grey','Black','Beige','Multicoloured','Monochrome','Undetermined'}
local allowed={}
for _,v in ipairs(M.values) do allowed[v]=true end
function M.parse(r)
    assert(allowed[r.ImageColour],'Invalid predominant image colour')
    assert(allowed[r.BackgroundColour] or r.BackgroundColour=='No Distinct Background','Invalid background colour')
    assert(r.SecondaryColour=='' or (allowed[r.SecondaryColour] and r.SecondaryColour~=r.ImageColour),'Invalid secondary colour')
    return {imageColour=r.ImageColour,backgroundColour=r.BackgroundColour,secondaryColour=r.SecondaryColour}
end
function M.read(p)
    local t={}
    for _,k in ipairs(M.fields) do t[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
    return t
end
function M.same(a,b)
    for _,k in ipairs(M.fields) do if a[k]~=b[k] then return false end end
    return true
end
function M.write(p,t)
    for _,k in ipairs(M.fields) do p:setPropertyForPlugin(_PLUGIN,k,t[k]) end
end
return M
