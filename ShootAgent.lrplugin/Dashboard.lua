local M={}
local T=import 'LrTasks'
local D=import 'LrDialogs'
local V=import 'LrView'
local function mod(n) return dofile(import('LrPathUtils').child(_PLUGIN.path,n..'.lua')) end
local model=mod('StudioModel')
local function rate(n,total)
    return total==0 and 'No ratings yet' or string.format('%d of %d rated photos  (%.1f%%)',n,total,100*n/total)
end
local function run(ctx,portfolio)
    local cat=import('LrApplication').activeCatalog()
    local f=V.osFactory()
    local v=import('LrBinding').makePropertyTable(ctx)
    local title=portfolio and 'Portfolio dashboard' or 'Shoot dashboard'
    local photos=portfolio and cat:getAllPhotos() or (cat:getTargetPhoto() and cat:getTargetPhotos() or {})
    if #photos==0 then D.message(title,'Select a shoot or a set of photographs first.','info');return end
    local progress=import('LrProgressScope'){title=title,functionContext=ctx}
    progress:setCancelable(true)
    local data={[1]=model.stats()}
    local options={{title=portfolio and 'All picked, green stills' or 'Current selection',value=1}}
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
        if not portfolio or eligible.ready(p) then
            model.add(data[1],p)
            if portfolio then
                for name in pairs(model.projects(p)) do group('Project  /  '..name,p) end
                local year=(p:getRawMetadata('dateTimeOriginalISO8601') or ''):match('^%d%d%d%d')
                if year then group('Year  /  '..year,p) end
            end
        end
    end
    progress:done()
    table.sort(options,function(a,b)return a.title<b.title end)
    v.scope=1
    local function refresh()
        local s=data[v.scope]
        v.total=s.n..' photographs'
        if portfolio then
            v.report='Lightroom stars   ·   4 or 5 stars\n'..rate(s.strong,s.manual)..'\n'..(s.n-s.manual)..' unrated\n\nAI assessment   ·   4 or 5 stars\n'..rate(s.aiStrong,s.ai)..'\n'..(s.n-s.ai)..' unassessed'
        else
            v.report=string.format('%d    Unlabelled — ready for editing advice\n%d    Yellow or green — ready for critique\n%d    Excluded from feedback\n\n%d    Awaiting review across this selection',s.edit,s.critique,s.other,s.review)
        end
    end
    v:addObserver('scope',refresh);refresh()
    local content=f:column{bind_to_object=v,spacing=10,
        f:popup_menu{value=V.bind('scope'),items=options,width=450},
        f:static_text{title=V.bind('total'),font='<system/bold>',width=450},
        f:static_text{title=V.bind('report'),height_in_lines=8,width=450},
        f:static_text{title=portfolio and 'Only picked green stills count. Each percentage uses its own rated subset. Lightroom stars may include copied AI ratings. Projects can overlap.' or 'Select the whole shoot in Grid for a complete count. Review can overlap with either feedback stage.',width=450,height_in_lines=3}}
    local result=D.presentModalDialog{title=title,contents=content,actionVerb=portfolio and 'Done' or 'Process selection',otherVerb=not portfolio and 'Review decisions' or nil}
    if not portfolio then
        if result=='ok' then mod('ProcessPhotos') elseif result=='other' then mod('VisualReview') end
    end
end
function M.show(portfolio)
    T.startAsyncTask(function()
        local ok,err=T.pcall(function() import('LrFunctionContext').callWithContext('Dashboard',function(ctx)run(ctx,portfolio)end) end)
        if not ok then D.message('Dashboard unavailable',tostring(err),'critical') end
    end)
end
return M
