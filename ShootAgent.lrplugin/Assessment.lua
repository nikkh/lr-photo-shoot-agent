local M={}
M.version='pilot-2'
local rubrics={['pilot-1']={weights={25,20,15,25,15},thresholds={40,55,70,85}},['pilot-2']={weights={25,15,15,35,10},thresholds={45,57,70,80}}}
function M.supports(version) return rubrics[version]~=nil end
M.header='PhotoID,PhotoUUID,BatchID,RubricVersion,Composition,Focus,Exposure,Impact,Cleanliness,Rationale'
M.fields={'aiRating','aiScore','aiComposition','aiFocus','aiExposure','aiImpact','aiCleanliness','aiRationale','aiRubric','aiAssessmentDate','aiAssessmentBatch'}
M.guidedHeader=M.header..',EditingGuidance'
M.guidedFields={}
for i,k in ipairs(M.fields) do M.guidedFields[i]=k end
M.guidedFields[#M.guidedFields+1]='editingGuidance'
function M.parse(r,stage)
    local guidance
    if stage then
        guidance=r.EditingGuidance
        assert(type(guidance)=='string' and #guidance<=480 and not guidance:find('%c'),'Invalid editing guidance for '..r.PhotoID)
        if stage=='Editing advice' or stage=='Constructive critique' then
            assert(guidance:match('%S'),'Missing editing guidance for '..r.PhotoID)
        else
            assert(guidance=='','Unexpected editing guidance for '..r.PhotoID)
        end
    end
    local rubric=assert(rubrics[r.RubricVersion],'Unsupported AI assessment rubric')
    local names={'Composition','Focus','Exposure','Impact','Cleanliness'}
    local weights=rubric.weights
    local values,score={},0
    for i,k in ipairs(names) do
        local v=tonumber(r[k])
        assert(v and v>=0 and v<=10 and v==math.floor(v),'Invalid assessment criterion: '..k)
        values[i]=v
        score=score+v*weights[i]/10
    end
    assert(r.Rationale:match('%S') and #r.Rationale<=1024,'Assessment rationale required')
    local t=rubric.thresholds
    local rating=score<t[1] and 1 or score<t[2] and 2 or score<t[3] and 3 or score<t[4] and 4 or 5
    return {editingGuidance=guidance,aiRating=tostring(rating),aiScore=string.format('%.1f',score),
        aiComposition=tostring(values[1]),aiFocus=tostring(values[2]),aiExposure=tostring(values[3]),
        aiImpact=tostring(values[4]),aiCleanliness=tostring(values[5]),aiRationale=r.Rationale,
        aiRubric=r.RubricVersion,aiAssessmentBatch=r.BatchID}
end
function M.read(p,guided)
    local t={}
    for _,k in ipairs(guided and M.guidedFields or M.fields) do t[k]=p:getPropertyForPlugin(_PLUGIN,k) or '' end
    return t
end
function M.same(a,b)
    for _,k in ipairs(M.fields) do if a[k]~=b[k] then return false end end
    return a.editingGuidance==b.editingGuidance
end
function M.write(p,a,date)
    for _,k in ipairs(a.editingGuidance~=nil and M.guidedFields or M.fields) do
        p:setPropertyForPlugin(_PLUGIN,k,k=='aiAssessmentDate' and date or assert(a[k],'Missing assessment field'))
    end
end
return M

