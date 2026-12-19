local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local function mod(name) return dofile(Paths.child(_PLUGIN.path,name..'.lua')) end
local layout,rules=mod('CollectionLayout'),mod('ManagedSmartCollectionRules')

local old=rules.redundantWorkflowReview
local replacement=rules.review[1]
local function inspect(catalog)
    local workflow=layout.group(catalog,'Workflow')
    local candidate=workflow and layout.find(workflow,old[1],false)
    if not candidate then return nil,'The redundant workflow collection is already absent.' end
    local search=candidate:isSmartCollection() and candidate:getSearchDescription()
    if type(candidate.delete)~='function' or not (rules.same(search,old[2]) or rules.same(search,old[3][1])) then
        return nil,'The workflow collection has custom rules or cannot be removed.'
    end
    local review=layout.group(catalog,'Review')
    local queue=review and layout.find(review,replacement[1],false)
    if not (queue and queue:isSmartCollection() and rules.same(queue:getSearchDescription(),replacement[2])) then
        return nil,'Removal requires the standard Outstanding Issues collection in Review.'
    end
    return {collection=candidate,rule=search,queueID=queue.localIdentifier,parentID=workflow.localIdentifier}
end

local function run(catalog)
    local plan,reason=inspect(catalog)
    if not plan then Dialogs.message('Redundant workflow collection',reason,'info'); return end
    local summary='Remove Workflow / '..old[1]..'?\n\nReview / '..replacement[1]
        ..' includes every photo shown by this workflow collection. Only the workflow collection will be removed.'
    if Dialogs.confirm('Remove redundant workflow collection',summary,'Remove collection','Cancel')~='ok' then return end
    layout.gate(catalog,'Remove redundant workflow collection',function()
        local live=inspect(catalog)
        assert(live and live.collection.localIdentifier==plan.collection.localIdentifier
            and live.queueID==plan.queueID and live.parentID==plan.parentID and rules.same(live.rule,plan.rule),
            'The collections changed. Preview the removal again.')
        assert(live.collection:delete()~=false,'Lightroom declined the removal.')
    end)
    assert(not layout.find(assert(layout.group(catalog,'Workflow')),old[1],false),'The workflow collection still exists.')
    Dialogs.message('Redundant workflow collection removed','Use Review / Outstanding Issues to find photos requiring review.','info')
end

Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function() run(import('LrApplication').activeCatalog()) end)
    if not ok then Dialogs.message('Collection removal failed',tostring(err),'critical') end
end)
