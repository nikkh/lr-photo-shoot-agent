local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function rule(criteria,operation,value) return {criteria=criteria,operation=operation,value=value} end
local function desc(...) local t={...}; t.combine='intersect'; return t end
local open=rule(prefix..'reviewStatus','all','Review required')
local complete=rule(prefix..'reviewStatus','all','Complete')
local defs={
    Workflow={
        {'01 - Awaiting Assessment',desc(rule('pick','==',0))},
        {'02 - Awaiting Development',desc(rule('pick','==',1),rule('labelColor','==','none'))},
        {'03 - Awaiting Classification',desc(rule('labelColor','==',2),rule('pick','!=',-1),rule('fileFormat','!=','VIDEO'))},
        {'04 - Ready for Use',desc(rule('pick','==',1),rule('labelColor','==',3),complete)},
        {'05 - Rejected',desc(rule('pick','==',-1),rule('labelColor','!=',1))},
        {'06 - To Delete',desc(rule('pick','==',-1),rule('labelColor','==',1))},
        {'07 - Classified - Review Required',desc(rule('labelColor','==',3),open)},
    },
    Review={
        {'Outstanding Issues',desc(open)},
        {'Proposed Keywords',desc(open,rule(prefix..'proposedKeywords','notEmpty',''))},
        {'Metadata Conflicts',desc(open,rule(prefix..'reviewCategories','all','Metadata conflict'))},
        {'Identification Required',desc(open,{combine='union',rule(prefix..'reviewCategories','all','Species'),rule(prefix..'reviewCategories','all','Subject identification')})},
    },
    Health={
        {'Missing Genre',desc(rule('keywords','noneOf','GENRE'))},
        {'Awaiting AI Enrichment',desc({combine='union',rule(prefix..'aiEnrichmentVersion','empty',''),rule(prefix..'aiEnrichmentVersion','noneOf','enrichment-1')},rule('fileFormat','!=','VIDEO'),rule('pick','!=',-1))},
        {'Missing Subject',desc(rule('keywords','noneOf','~WHAT'))},
        {'Missing Location',desc(rule('keywords','noneOf','~WHERE'))},
        {'Without Keywords',desc(rule('keywords','empty',''))},
    },
    ['AI Ratings']={}
}
local ai=defs['AI Ratings']
for i=5,1,-1 do ai[#ai+1]={i..(i==1 and ' star' or ' stars'),desc(rule(prefix..'aiRating','all',tostring(i)),rule('fileFormat','!=','VIDEO'))} end
ai[#ai+1]={'Four stars and above',desc({combine='union',rule(prefix..'aiRating','all','4'),rule(prefix..'aiRating','all','5')},rule('fileFormat','!=','VIDEO'))}
ai[#ai+1]={'Not assessed',desc(rule(prefix..'aiRating','empty',''),rule('fileFormat','!=','VIDEO'),rule('pick','!=',-1))}
local order={'Workflow','Review','AI Ratings','Shoot Classification Batches','Photo Shoot Agent - Genre Migration','Health'}
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Consolidate collections',function()
            local catalog=App.activeCatalog()
            local root=layout.root(catalog)
            local oldSets={}
            for _,legacy in ipairs(order) do
                local old=layout.find(catalog,legacy,true)
                if old then
                    assert(not (root and layout.find(root,layout.groups[legacy],true)),'Conflicting collection sets: '..legacy)
                    -- Existing collection sets are only relocated by an explicit
                    -- supported SDK method. Never delete/recreate user collections.
                    assert(type(old.setParent)=='function','SDK does not support moving collection set: '..legacy..'. Move it manually before retrying.')
                    oldSets[legacy]=old
                end
            end
            local oldReview=layout.find(catalog,'Photo Shoot Agent - Review Queue',false)
            if oldReview then
                assert(oldReview:isSmartCollection() and same(oldReview:getSearchDescription(),defs.Review[1][2]),'Existing review queue rules differ; inspect manually')
                assert(type(oldReview.setParent)=='function','SDK does not support moving review collection')
                local reviewSet=layout.group(catalog,'Review')
                assert(not (reviewSet and layout.find(reviewSet,'Outstanding Issues',false)),'Conflicting review queues')
            end
            if Dialogs.confirm('Consolidate Photo Shoot Agent collections?',
                'Group existing Workflow, AI Ratings, batch history and migration queues under Photo Shoot Agent. Preserve collection identities. Add review and health diagnostics. Ready for Use will require completed review status. Existing personal/project collections and photo metadata remain unchanged. Existing custom rules are retained except the standard Ready for Use rule. Back up the catalogue first.',
                'Consolidate','Cancel')~='ok' then return end
            if not root then
                layout.gate(catalog,'Create Photo Shoot Agent root',function() assert(catalog:createCollectionSet('Photo Shoot Agent',nil,false)) end)
                root=assert(layout.root(catalog),'Root set missing')
            end
            for _,legacy in ipairs(order) do
                local name=layout.groups[legacy]
                local old=oldSets[legacy]
                if old then
                    local id=old.localIdentifier
                    layout.gate(catalog,'Move '..legacy,function() old:setParent(root); old:setName(name) end)
                    local moved=assert(layout.find(root,name,true),'Moved collection set missing')
                    assert(moved.localIdentifier==id,'Collection set identity changed')
                elseif not layout.find(root,name,true) then
                    layout.gate(catalog,'Create '..name,function() assert(catalog:createCollectionSet(name,root,false)) end)
                end
            end
            if oldReview then
                local id=oldReview.localIdentifier
                local parent=assert(layout.group(catalog,'Review'))
                layout.gate(catalog,'Move review queue',function() oldReview:setParent(parent); oldReview:setName('Outstanding Issues') end)
                assert(assert(layout.find(parent,'Outstanding Issues',false)).localIdentifier==id,'Review identity changed')
            end
            local retained={}
            for _,legacy in ipairs(order) do
                local parent=assert(layout.group(catalog,legacy))
                for _,d in ipairs(defs[legacy] or {}) do
                    local c=layout.find(parent,d[1],false)
                    if c then
                        assert(c:isSmartCollection(),'Regular collection conflict: '..d[1])
                        if not same(c:getSearchDescription(),d[2]) then
                            local originalReady=desc(rule('pick','==',1),rule('labelColor','==',3))
                            if legacy=='Workflow' and d[1]=='04 - Ready for Use' and same(c:getSearchDescription(),originalReady) then
                                assert(type(c.setSearchDescription)=='function','SDK cannot update Ready for Use rules')
                                layout.gate(catalog,'Update Ready for Use',function() c:setSearchDescription(d[2]) end)
                            else retained[#retained+1]=d[1] end
                        end
                    else
                        layout.gate(catalog,'Create '..d[1],function() assert(catalog:createSmartCollection(d[1],d[2],parent,false)) end)
                        assert(layout.find(parent,d[1],false),'Collection missing after creation')
                    end
                end
            end
            Dialogs.message('Collection consolidation complete','Existing collections retained. '..#retained..' existing nonstandard rules preserved.'..(#retained>0 and '\n'..table.concat(retained,'\n') or ''),'info')
        end)
    end)
    if not ok then Dialogs.message('Collection consolidation failed',tostring(err),'critical') end
end)
