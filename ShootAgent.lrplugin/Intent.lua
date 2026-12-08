local M={}
M.fields={'photographicIntent','photographicIntentSource','aiIntent','aiIntentEvidence','intentOverride'}
M.values={'Photographic work','Personal snapshot','Reference photograph','Undetermined'}
M.header='PhotoID,PhotoUUID,BatchID,Intent,Confidence,Evidence'
function M.valid(v)
    for _,x in ipairs(M.values) do if v==x then return true end end
    return false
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
    for _,k in ipairs(M.fields) do p:setPropertyForPlugin(_PLUGIN,k,t[k] or '') end
end
function M.effective(t)
    if t.intentOverride~='' then
        t.photographicIntent=t.intentOverride
        t.photographicIntentSource='Manual'
    else
        t.photographicIntent=t.aiIntent~='' and t.aiIntent or 'Undetermined'
        t.photographicIntentSource=t.aiIntent~='' and 'AI' or ''
    end
    return t
end
function M.propose(old,r)
    local t={}
    for _,k in ipairs(M.fields) do t[k]=old[k] end
    if r then
        assert(M.valid(r.Intent),'Invalid photographic intent')
        assert(r.Confidence=='High' or r.Confidence=='Uncertain','Invalid intent confidence')
        assert(r.Evidence:match('%S') and #r.Evidence<=1024 and not r.Evidence:find('%z'),'Intent evidence required')
        t.aiIntent=r.Confidence=='High' and r.Intent or 'Undetermined'
        t.aiIntentEvidence=r.Evidence
    end
    return M.effective(t)
end
return M
