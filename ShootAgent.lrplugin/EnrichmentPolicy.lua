local M={}
M.version='enrichment-1'
M.retiredBranches={'~PHOTOGRAPHY|~Purpose','~PHOTOGRAPHY|~Photographic Role','~ATTRIBUTE|~Emotion','~PHOTOGRAPHY|~Orientation','~PHOTOGRAPHY|~Type of Camera','~PHOTOGRAPHY|~Setting'}
M.retiredLeaves={'~ATTRIBUTE|~Characteristic|beautiful','~ATTRIBUTE|~Characteristic|cute','~ATTRIBUTE|~Characteristic|ugly','~ATTRIBUTE|~Characteristic|short','~ATTRIBUTE|~Characteristic|tall','~ATTRIBUTE|~Characteristic|record shot','~PHOTOGRAPHY|~Genre|video'}
M.characteristics={'abandoned','boarded-up','damaged','derelict','weathered','geometric','symmetrical','repetitive','textured','reflective','translucent','transparent','rusted','peeling','overgrown','former use','repurposed'}
local subjectRoots={['~built environment']=true,['~human activity']=true,['~living things']=true,['~natural world']=true,['~objects']=true}
local legacyCountries={uk=true,england=true,scotland=true,wales=true,['northern ireland']=true,usa=true}
function M.retired(path)
    local p=path:lower()
    for _,b in ipairs(M.retiredBranches) do b=b:lower(); if p==b or p:sub(1,#b+1)==b..'|' then return true end end
    for _,b in ipairs(M.retiredLeaves) do if p==b:lower() then return true end end
    return false
end
function M.assignable(path)
    local p=path:lower()
    if M.retired(path) or p:match('^~photography|~project|') then return false end
    if p:match('^~what|') then
        local branch=p:match('^~what|([^|]+)')
        if not subjectRoots[branch] then return false end
        local leaf=p:match('[^|]+$')
        if not leaf or leaf:match('^former ') or leaf=='boarded-up building' or leaf=='repurposed building' then return false end
    end
    local country=p:match('^~where|([^|]+)')
    if country and legacyCountries[country] then return false end
    return true
end
return M
