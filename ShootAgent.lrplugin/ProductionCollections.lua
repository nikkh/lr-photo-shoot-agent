local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local function r(c,o,v,v2) return {criteria=c,operation=o,value=v,value2=v2} end
local function d(...) local t={...}; t.combine='intersect'; return t end
local reviewed={
 {'','Record Shots',d(r('keywords','any','record shot',''),r('pick','!=',-1))},
 {'Photo Shoot Agent / 01 - Workflow','Rejected',d(r('pick','==',-1),r('labelColor','!=',1),r('keywords','noneOf','record shot',''))},
 {'Photo Shoot Agent / 01 - Workflow','To Delete',d(r('pick','==',-1),r('labelColor','==',1))},
 {'Photo Shoot Agent / 01 - Workflow','To Edit',d(r('pick','==',1),r('labelColor','==','none'),r('keywords','noneOf','record shot',''))},
 {'Photo Shoot Agent / 01 - Workflow','Unreviewed',d(r('pick','==',0),r('keywords','noneOf','record shot',''),r('fileFormat','!=','VIDEO'))},
 {'WIP','No GENRE',d(r('keywords','noneOf','GENRE',''),r('keywords','any','Photographic Work',''),r('pick','==',1))},
 {'WIP','No Purpose',d(r('keywords','noneOf','Purpose',''),r('fileFormat','!=','VIDEO'))},
 {'WIP','No WHAT',d(r('keywords','noneOf','~WHAT',''),r('fileFormat','!=','VIDEO'),r('labelColor','!=',1))},
 {'WIP','No WHERE',d(r('keywords','noneOf','~WHERE',''))},
 {'WIP','Unclassified Wildlife',d(r('keywords','noneOf','~WHAT',''),r('keywords','any','Wildlife',''),r('labelColor','!=',1))},
 {'Smart Collections','Without Keywords',d(r('keywords','empty'))},
 {'Smart Collections','Five Stars',d(r('rating','>=',5))},
 {'Photo Shoot Agent / 06 - Catalogue Health','Missing Purpose',d(r('keywords','noneOf','Purpose'))},
}
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function parent(catalog,path)
    local p=catalog
    for part in path:gmatch('[^/]+') do
        p=layout.find(p,part:match('^%s*(.-)%s*$'),true)
        if not p then return nil end
    end
    return p
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Production collections',function()
            local catalog=App.activeCatalog()
            local health=assert(layout.group(catalog,'Health'),'Consolidate collections first')
            local workflow=assert(layout.group(catalog,'Workflow'),'Consolidate collections first')
            local queue='Awaiting AI Enrichment'
            local rules=d({combine='union',r('sdktext:com.nikkh.lr-photo-shoot-agent.aiEnrichmentVersion','empty',''),r('sdktext:com.nikkh.lr-photo-shoot-agent.aiEnrichmentVersion','noneOf','enrichment-1')},r('fileFormat','!=','VIDEO'),r('pick','!=',-1))
            local existing=layout.find(health,queue,false)
            if existing then assert(existing:isSmartCollection() and same(existing:getSearchDescription(),rules),'Existing enrichment queue differs') end
            local pending,skipped={},{}
            for _,x in ipairs(reviewed) do
                local p=parent(catalog,x[1])
                local c=p and layout.find(p,x[2],false)
                if c then
                    if c:isSmartCollection() and same(c:getSearchDescription(),x[3]) and type(c.delete)=='function' then pending[#pending+1]={c=c,rule=x[3],name=x[1]..' / '..x[2]}
                    else skipped[#skipped+1]=x[2] end
                end
            end
            local names={}
            for _,e in ipairs(pending) do names[#names+1]=e.name end
            local summary='Create or retain Awaiting AI Enrichment. Remove '..#pending..' audited legacy Smart Collections with unchanged rules. No photos deleted. Published, native ratings, personal projects and migration queues retained.\n'..table.concat(names,'\n')..'\nSkipped: '..table.concat(skipped,', ')
            if Dialogs.confirm('Rationalise legacy Smart Collections?',summary,'Apply','Cancel')~='ok' then return end
            if not existing then
                layout.gate(catalog,'Create enrichment queue',function() assert(catalog:createSmartCollection(queue,rules,health,false)) end)
            end
            assert(layout.find(health,queue,false),'Enrichment queue not created')
            layout.gate(catalog,'Remove audited legacy collections',function()
                for _,e in ipairs(pending) do assert(e.c:isSmartCollection() and same(e.c:getSearchDescription(),e.rule),'Collection rules changed') end
                for _,e in ipairs(pending) do e.c:delete() end
            end)
            Dialogs.message('Production collections configured',#pending..' legacy collections removed. '..#skipped..' retained for review. Enrichment queue available in Catalogue Health.','info')
        end)
    end)
    if not ok then Dialogs.message('Collection cleanup failed',tostring(err),'critical') end
end)
