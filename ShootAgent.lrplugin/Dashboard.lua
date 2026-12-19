local M={}
local T=import 'LrTasks'
local D=import 'LrDialogs'
local V=import 'LrView'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local model=mod('StudioModel')
local function rate(n,total)
    return total==0 and 'No ratings yet' or string.format('%d of %d rated photos  (%.1f%%)',n,total,100*n/total)
end
local function run(ctx)
    local cat=import('LrApplication').activeCatalog()
    local f=V.osFactory()
    local v=import('LrBinding').makePropertyTable(ctx)
    local title='Portfolio dashboard'
    local photos=cat:getAllPhotos()
    if #photos==0 then D.message(title,'The catalogue has no photographs to summarise.','info');return end
    local progress=import('LrProgressScope'){title=title,functionContext=ctx}
    progress:setCancelable(true)
    local data={[1]=model.stats()}
    local candidates={[1]={}}
    local options={{title='All picked, green stills',value=1}}
    local groups={}
    local function record(id,photo)
        local manual,ai=model.add(data[id],photo)
        if model.portfolioCandidate(manual,ai) then
            candidates[id][#candidates[id]+1]=photo
        end
    end
    local function group(name,p)
        if not groups[name] then
            local id=#data+1
            groups[name]=id;data[id]=model.stats()
            candidates[id]={}
            options[#options+1]={title=name,value=id}
        end
        record(groups[name],p)
    end
    local eligible=mod('QualityEligibility')
    for i,p in ipairs(photos) do
        if i%50==1 then
            progress:setPortionComplete(i-1,#photos);T.yield()
            if progress:isCanceled() then return end
        end
        if eligible.ready(p) then
            record(1,p)
            for name in pairs(model.projects(p)) do group('Project  /  '..name,p) end
            local year=(p:getRawMetadata('dateTimeOriginalISO8601') or ''):match('^%d%d%d%d')
            if year then group('Year  /  '..year,p) end
        end
    end
    progress:done()
    table.sort(options,function(a,b)return a.title<b.title end)
    v.scope=1
    local function refresh()
        local s=data[v.scope]
        v.total=s.n..' photographs'
        local n=#candidates[v.scope]
        v.candidateTitle=n==1 and 'Open 1 candidate' or ('Open '..n..' candidates')
        v.hasCandidates=n>0
        v.report='Lightroom stars   ·   4 or 5 stars\n'..rate(s.strong,s.manual)..'\n'..(s.n-s.manual)..' unrated\n\nAI assessment   ·   4 or 5 stars\n'..rate(s.aiStrong,s.ai)..'\n'..(s.n-s.ai)..' unassessed'
    end
    v:addObserver('scope',refresh);refresh()
    local content,chosen
    content=f:column{bind_to_object=v,spacing=10,
        f:popup_menu{value=V.bind('scope'),items=options,width=450},
        f:static_text{title=V.bind('total'),font='<system/bold>',width=450},
        f:static_text{title=V.bind('report'),height_in_lines=8,width=450},
        f:push_button{title=V.bind('candidateTitle'),enabled=V.bind('hasCandidates'),width=180,action=function()
            if v.hasCandidates then
                chosen=v.scope
                D.stopModalWithResult(content,'candidates')
            end
        end},
        f:static_text{title='Candidates are picked, green photos with four or five stars from either rating.',width=450,height_in_lines=2},
        f:static_text{title='Only picked green stills count. Each percentage uses its own rated subset. Lightroom stars may include copied AI ratings. Projects can overlap.',width=450,height_in_lines=3}}
    local result=D.presentModalDialog{title=title,contents=content,actionVerb='Done'}
    if result=='candidates' and chosen then
        local scope
        for _,option in ipairs(options) do
            if option.value==chosen then scope=option.title;break end
        end
        return candidates[chosen],'Portfolio candidates · '..scope
    end
end
function M.show()
    T.startAsyncTask(function()
        local ok,err=T.pcall(function()
            local photos,title
            import('LrFunctionContext').callWithContext('Dashboard',function(ctx)
                photos,title=run(ctx)
            end)
            if photos then mod('PhotoAssessment').show(photos,nil,title) end
        end)
        if not ok then D.message('Dashboard unavailable',tostring(err),'critical') end
    end)
end
return M
