-- Conservative controlled vocabulary; unknown terminology goes to review.
local M={}
M.header='PhotoID,PhotoUUID,BatchID,KeywordPath,Confidence,Evidence'
local terms={
 Action={flying={'flight','in flight','bird in flight'},perching={'perched','perch'},swimming={'swim','swimming'},wading={'wade'},feeding={'eating','foraging'},preening={'grooming'},walking={'walk'},running={'run'},resting={'rest'},hunting={'hunt'},hovering={'hover'},diving={'dive'},landing={'land'},['taking off']={'takeoff','take off'}},
 Characteristic={weathered={},rusted={'rusty'},peeling={},overgrown={},damaged={},geometric={},symmetrical={'symmetric'},repetitive={},textured={},reflective={},translucent={},transparent={},['boarded-up']={'boarded up'}},
 Material={brick={'bricks'},stone={},wood={'timber'},glass={},metal={},concrete={},plastic={},paper={},ceramic={'ceramics'},fabric={'textile'},leather={}}
}
local function norm(s) return s:lower():gsub('[%s%-_]+',''):gsub('[^%w]','') end
function M.decide(path,confidence,exact,exported)
    local branch,name=path:match('^~ATTRIBUTE|~([^|]+)|([^|]+)$')
    if not branch or not terms[branch] or not name:match('^[a-z][a-z %-]*$') or #name>64 then return nil,'Outside controlled attribute vocabulary' end
    if confidence~='High' then return nil,'Observation requires human confirmation' end
    local aliases=terms[branch][name]
    if not aliases then return nil,'Terminology requires human confirmation' end
    local parent='~ATTRIBUTE|~'..branch
    if not exact[parent] or not exported[parent] then return nil,'Parent not available in export and catalogue' end
    if exact[path] and exported[path] then return path,'existing' end
    if exact[path] or exported[path] then return nil,'Catalogue vocabulary changed since export' end
    local wanted={[norm(name)]=true}
    for _,a in ipairs(aliases) do wanted[norm(a)]=true end
    for p,k in pairs(exact) do
        if p:sub(1,#parent+1)==parent..'|' then
            if wanted[norm(k:getName())] then return nil,'Possible equivalent keyword: '..p end
            for _,a in ipairs(k:getSynonyms() or {}) do
                if wanted[norm(a)] then return nil,'Possible synonym: '..p end
            end
        end
    end
    return path,'create'
end
return M
