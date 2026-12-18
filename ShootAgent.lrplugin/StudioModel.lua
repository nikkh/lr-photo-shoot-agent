-- Selection, grouping and assessment rules shared by the preview screens.
local M={}
function M.stage(p)
    if p:getRawMetadata('isVideo') then return 'Video' end
    local c=p:getRawMetadata('colorNameForLabel')
    if p:getRawMetadata('pickStatus')==-1 or c=='red' then return 'Rejected' end
    if c=='none' then return 'Editing advice' end
    -- An empty colour and a custom text label can look alike. Only treat
    -- an ambiguous value as unlabelled when the label text is also empty.
    if c==nil or c=='' or c=='gray' or c=='grey' or c=='white' then
        local ok,label=pcall(function() return p:getRawMetadata('label') end)
        if ok and (label==nil or label=='') then return 'Editing advice' end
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
function M.projects(p)
    local names={}
    for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
        local cur=k
        while cur and cur:getParent() do
            local parent=cur:getParent()
            if parent:getName()=='~Project' and parent:getParent() and parent:getParent():getName()=='~PHOTOGRAPHY' then
                names[cur:getName()]=true;break
            end
            cur=parent
        end
    end
    return names
end
function M.stats()
    return {n=0,classified=0,manual=0,strong=0,ai=0,aiStrong=0,review=0,edit=0,critique=0,other=0}
end
function M.add(s,p)
    s.n=s.n+1
    if (p:getPropertyForPlugin(_PLUGIN,'classifiedBatch') or '')~='' then s.classified=s.classified+1 end
    local rating=tonumber(p:getRawMetadata('rating')) or 0
    local ai=tonumber(p:getPropertyForPlugin(_PLUGIN,'aiRating')) or 0
    if rating>0 then s.manual=s.manual+1 end
    if rating>=4 then s.strong=s.strong+1 end
    if ai>0 then s.ai=s.ai+1 end
    if ai>=4 then s.aiStrong=s.aiStrong+1 end
    if p:getPropertyForPlugin(_PLUGIN,'reviewStatus')=='Review required' then s.review=s.review+1 end
    local stage=M.stage(p)
    local k=stage=='Editing advice' and 'edit' or stage=='Constructive critique' and 'critique' or 'other'
    s[k]=s[k]+1
end
return M
