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
    local options={{title='All picked, green stills',value=1}}
    local groups={}
    local function group(name,p)
        if not groups[name] then
            local id=#data+1
            groups[name]=id;data[id]=model.stats()
            options[#options+1]={title=name,value=id}
        end
        model.add(data[groups[name]],p)
    end
    local eligible=mod('QualityEligibility')
    for i,p in ipairs(photos) do
        if i%50==1 then
            progress:setPortionComplete(i-1,#photos);T.yield()
            if progress:isCanceled() then return end
        end
        if eligible.ready(p) then
            model.add(data[1],p)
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
        v.report='Lightroom stars   ·   4 or 5 stars\n'..rate(s.strong,s.manual)..'\n'..(s.n-s.manual)..' unrated\n\nAI assessment   ·   4 or 5 stars\n'..rate(s.aiStrong,s.ai)..'\n'..(s.n-s.ai)..' unassessed'
    end
    v:addObserver('scope',refresh);refresh()
    local content=f:column{bind_to_object=v,spacing=10,
        f:popup_menu{value=V.bind('scope'),items=options,width=450},
        f:static_text{title=V.bind('total'),font='<system/bold>',width=450},
        f:static_text{title=V.bind('report'),height_in_lines=8,width=450},
        f:static_text{title='Only picked green stills count. Each percentage uses its own rated subset. Lightroom stars may include copied AI ratings. Projects can overlap.',width=450,height_in_lines=3}}
    D.presentModalDialog{title=title,contents=content,actionVerb='Done'}
end
function M.show()
    T.startAsyncTask(function()
        local ok,err=T.pcall(function() import('LrFunctionContext').callWithContext('Dashboard',run) end)
        if not ok then D.message('Dashboard unavailable',tostring(err),'critical') end
    end)
end
return M
