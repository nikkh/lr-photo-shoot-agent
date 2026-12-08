local M={}
M.version='enrichment-1'
M.retiredBranches={'~PHOTOGRAPHY|~Purpose','~PHOTOGRAPHY|~Photographic Role','~ATTRIBUTE|~Emotion','~PHOTOGRAPHY|~Orientation','~PHOTOGRAPHY|~Type of Camera','~PHOTOGRAPHY|~Setting'}
M.retiredLeaves={'~ATTRIBUTE|~Characteristic|beautiful','~ATTRIBUTE|~Characteristic|cute','~ATTRIBUTE|~Characteristic|ugly','~ATTRIBUTE|~Characteristic|short','~ATTRIBUTE|~Characteristic|tall','~ATTRIBUTE|~Characteristic|record shot','~PHOTOGRAPHY|~Genre|video'}
M.characteristics={'abandoned','boarded-up','damaged','derelict','weathered','geometric','symmetrical','repetitive','textured','reflective','translucent','transparent','rusted','peeling','overgrown'}
function M.retired(path)
    local p=path:lower()
    for _,b in ipairs(M.retiredBranches) do b=b:lower(); if p==b or p:sub(1,#b+1)==b..'|' then return true end end
    for _,b in ipairs(M.retiredLeaves) do if p==b:lower() then return true end end
    return false
end
function M.assignable(path)
    return not M.retired(path) and not path:lower():match('^~photography|~project|') and not path:lower():match('^~what|~concept|')
end
return M
