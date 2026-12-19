local M={}
local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function rule(criteria,operation,value) return {criteria=criteria,operation=operation,value=value} end
local function intersect(...) local t={...};t.combine='intersect';return t end
local pick=rule('pick','==',1)
local green=rule('labelColor','==',3)
local yellow=rule('labelColor','==',2)
local still=rule('fileFormat','!=','VIDEO')
local notRed=rule('labelColor','!=',1)
local unflagged=rule('pick','==',0)
local noLabel=rule('labelColor','==','none')
local rejected=rule('pick','==',-1)
local open=rule(prefix..'reviewStatus','all','Review required')
local complete=rule(prefix..'reviewStatus','all','Complete')

M.workflow={
    {'01 - Awaiting Assessment',intersect(unflagged,notRed,still),{intersect(unflagged)}},
    {'02 - Awaiting Development',intersect(pick,noLabel,still),{intersect(pick,noLabel)}},
    {'03 - Awaiting Classification',intersect(yellow,pick,still),{intersect(yellow,rule('pick','!=',-1),still)}},
    {'04 - Ready for Use',intersect(pick,green,still),{intersect(pick,green,complete),intersect(pick,green)}},
    {'05 - Rejected',intersect(rejected,notRed)},
    {'06 - To Delete',intersect(rejected,rule('labelColor','==',1))},
}

M.redundantWorkflowReview={'07 - Classified - Review Required',intersect(green,pick,still,open),{intersect(green,open)}}

M.review={
    {'Outstanding Issues',intersect(open)},
    {'Proposed Keywords',intersect(open,rule(prefix..'proposedKeywords','notEmpty',''))},
    {'Metadata Conflicts',intersect(open,rule(prefix..'reviewCategories','all','Metadata conflict'))},
    {'Identification Required',intersect(open,{combine='union',rule(prefix..'reviewCategories','all','Species'),
        rule(prefix..'reviewCategories','all','Subject identification')})},
}

M.ratings={}
local function rating(score) return rule(prefix..'aiRating','all',tostring(score)) end
local function addRating(name,filter)
    M.ratings[#M.ratings+1]={name,intersect(filter,still,pick,green),{intersect(filter,still)}}
end
for i=5,1,-1 do addRating(i..(i==1 and ' star' or ' stars'),rating(i)) end
addRating('Four stars and above',{combine='union',rating(4),rating(5)})

-- Smart Collection rule order can change when Lightroom displays it.
local function canonical(value)
    if type(value)~='table' then return type(value)..string.format('%q',tostring(value)) end
    local parts={}
    for key,item in pairs(value) do
        local unordered=type(key)=='number' and (value.combine=='intersect' or value.combine=='union')
        parts[#parts+1]=(unordered and '*' or canonical(key))..'='..canonical(item)
    end
    table.sort(parts)
    return '{'..table.concat(parts,',')..'}'
end
function M.same(a,b) return canonical(a)==canonical(b) end

return M
