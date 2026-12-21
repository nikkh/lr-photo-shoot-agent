-- Selection, grouping and assessment rules shared by the preview screens.
local M={}
local function mod(name) return dofile(import('LrPathUtils').child(_PLUGIN.path,name..'.lua')) end

function M.stage(p,legacyReader)
    if p:getRawMetadata('isVideo') then return 'Video' end
    local c=p:getRawMetadata('colorNameForLabel')
    if p:getRawMetadata('pickStatus')==-1 or c=='red' then return 'Rejected' end
    if legacyReader=='raw' and c=='none' then return 'Editing advice' end
    local grey=c=='gray' or c=='grey'
    -- A grey Lightroom label indicator with no readable label text is unlabelled.
    if c==nil or c=='' or c=='none' or grey or c=='white' then
        local ok,label=pcall(function()
            if legacyReader=='raw' then return p:getRawMetadata('label') end
            return p:getFormattedMetadata('label')
        end)
        if ok and (label==nil or label=='') then return 'Editing advice' end
        if not ok and c=='none' then return 'Editing advice' end
        if not legacyReader and grey and (not ok or label==false) then return 'Editing advice' end
    end
    if c=='yellow' or c=='green' then return 'Constructive critique' end
    return 'Other label'
end
function M.read(p)
    local t={}
    for _,key in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords','classifiedBatch','reviewIssueLedger'}) do
        t[key]=p:getPropertyForPlugin(_PLUGIN,key) or ''
    end
    return t
end
function M.group(photos,issues,question)
    local groups,index={},{}
    for _,p in ipairs(photos) do
        local t=M.read(p)
        if t.reviewStatus=='Review required' and p:getRawMetadata('pickStatus')~=-1 then
            local open={}
            for _,r in ipairs(issues.load(p,t)) do
                if r.status=='Open' then open[#open+1]=r end
            end
            local r=open[1]
            if r then
                -- Multiple questions and grouped legacy records stay individual.
                local key='one/'..tostring(p.localIdentifier)
                if #open==1 and not r.key:match('^legacy%-') then
                    key='group/'..issues.pack{{key=r.key,category=r.category,reason=r.reason,proposed=r.proposed,incorrect=r.incorrect}}
                end
                -- Never offer a shared decision for different current questions.
                if question then key=key..'\0'..question(p,r) end
                local g=index[key]
                if not g then
                    g={items={},issue=r,count=#open}
                    index[key]=g;groups[#groups+1]=g
                end
                g.items[#g.items+1]={photo=p,snapshot=t}
            end
        end
    end
    table.sort(groups,function(a,b)
        if #a.items~=#b.items then return #a.items>#b.items end
        return tostring(a.items[1].photo.localIdentifier)<tostring(b.items[1].photo.localIdentifier)
    end)
    return groups
end
local function findProject(keyword)
    local cur=keyword
    while cur do
        local parent=cur:getParent()
        if not parent then break end
        if parent:getName()=='~Project' then
            local root=parent:getParent()
            if root and root:getName()=='~PHOTOGRAPHY' then return cur:getName() end
        end
        cur=parent
    end
    return false
end
function M.projectNames(keywords,cache)
    local names={}
    for _,keyword in ipairs(keywords or {}) do
        local key=keyword.localIdentifier or keyword
        local name=cache and cache[key]
        if name==nil then
            name=findProject(keyword)
            if cache then cache[key]=name end
        end
        if name then names[name]=true end
    end
    return names
end
function M.projects(p)
    return M.projectNames(p:getRawMetadata('keywords'))
end
function M.stats()
    return {n=0,classified=0,manual=0,strong=0,ai=0,aiStrong=0,review=0,edit=0,critique=0,other=0}
end
function M.addRatings(s,rating,ai)
    s.n=s.n+1
    if rating>0 then s.manual=s.manual+1 end
    if rating>=4 then s.strong=s.strong+1 end
    if ai>0 then s.ai=s.ai+1 end
    if ai>=4 then s.aiStrong=s.aiStrong+1 end
end
function M.add(s,p)
    if (p:getPropertyForPlugin(_PLUGIN,'classifiedBatch') or '')~='' then s.classified=s.classified+1 end
    local rating=tonumber(p:getRawMetadata('rating')) or 0
    local ai=tonumber(p:getPropertyForPlugin(_PLUGIN,'aiRating')) or 0
    M.addRatings(s,rating,ai)
    if p:getPropertyForPlugin(_PLUGIN,'reviewStatus')=='Review required' then s.review=s.review+1 end
    local stage=M.stage(p)
    local k=stage=='Editing advice' and 'edit' or stage=='Constructive critique' and 'critique' or 'other'
    s[k]=s[k]+1
    return rating,ai
end

function M.portfolioCandidate(manual,ai)
    return manual==4 or manual==5 or ai==4 or ai==5
end
-- Primary workflow buckets are exclusive. Review and quality lists can overlap.
function M.shoot(photos,advance)
    local eligible,issues=mod('QualityEligibility'),mod('ReviewIssues')
    local s={cull={},develop={},yellow={},ready={},rejected={},other={},videos={},
        missingGPS={},review={},aiHigher={},manualHigher={},largeGap={},candidates={},aiFive={},manualFive={},
        manual={0,0,0,0,0},ai={0,0,0,0,0},paired=0,flags={[1]=0,[0]=0,[-1]=0},unknownFlags=0,otherDetails={}}
    local function add(bucket,photo)
        bucket[#bucket+1]=photo
    end
    for index,photo in ipairs(photos) do
        if advance and index%50==1 and not advance(index-1) then return end
        local stage=M.stage(photo)
        local pick=photo:getRawMetadata('pickStatus')
        local label=photo:getRawMetadata('colorNameForLabel')
        if stage~='Video' then
            if s.flags[pick] then s.flags[pick]=s.flags[pick]+1
            else s.unknownFlags=s.unknownFlags+1 end
        end
        if stage=='Video' then
            add(s.videos,photo)
        elseif stage=='Rejected' then
            add(s.rejected,photo)
        elseif pick==0 then
            add(s.cull,photo)
        elseif pick==1 and stage=='Editing advice' then
            add(s.develop,photo)
        elseif pick==1 and label=='yellow' then
            add(s.yellow,photo)
            local gps=photo:getRawMetadata('gps')
            if type(gps)~='table' or type(gps.latitude)~='number' or type(gps.longitude)~='number' then
                add(s.missingGPS,photo)
            end
        elseif eligible.ready(photo) then
            add(s.ready,photo)
        else
            add(s.other,photo)
            local ok,labelText=pcall(function() return photo:getFormattedMetadata('label') end)
            local colour=label and label~='' and label or 'unavailable'
            local description=({[1]='Picked',[0]='Unflagged',[-1]='Rejected'})[pick] or 'Flag unavailable'
            description=description..' · '..(ok and labelText and labelText~='' and ('Label: '..labelText)
                or 'No readable label text')..' · Colour: '..colour
            s.otherDetails[description]=(s.otherDetails[description] or 0)+1
        end
        if stage~='Video' and stage~='Rejected' and photo:getPropertyForPlugin(_PLUGIN,'reviewStatus')=='Review required' then
            local snapshot=M.read(photo)
            for _,issue in ipairs(issues.load(photo,snapshot)) do
                if issue.status=='Open' then add(s.review,photo);break end
            end
        end
    end
    for index,photo in ipairs(s.ready) do
        if advance and index%50==1 and not advance(#photos) then return end
        local manual=tonumber(photo:getRawMetadata('rating')) or 0
        local ai=tonumber(photo:getPropertyForPlugin(_PLUGIN,'aiRating')) or 0
        if s.manual[manual] and s.ai[ai] then
            s.manual[manual]=s.manual[manual]+1
            s.ai[ai]=s.ai[ai]+1
            s.paired=s.paired+1
            if math.abs(ai-manual)>=2 then add(s.largeGap,photo) end
            if ai>manual then add(s.aiHigher,photo)
            elseif manual>ai then add(s.manualHigher,photo) end
        end
        if ai==5 then add(s.aiFive,photo) end
        if manual==5 then add(s.manualFive,photo) end
        if M.portfolioCandidate(manual,ai) then add(s.candidates,photo) end
    end
    return s
end

return M
