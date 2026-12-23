_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={}
function import(name) return sdk[name] end
sdk.LrPathUtils={child=function(a,b) return a..'/'..b end}
sdk.LrTasks={startAsyncTask=function(fn) fn() end,pcall=pcall}
sdk.LrFunctionContext={callWithContext=function(_,fn) fn({}) end}
sdk.LrBinding={makePropertyTable=function() return {} end}
sdk.LrView={bind=function(key) return key end,osFactory=function()
    return setmetatable({},{__index=function() return function(_,description) return description end end})
end}
local alerts={}
sdk.LrDialogs={message=function(title,details,kind) alerts[#alerts+1]={title,details,kind} end}
local function mod(name) return dofile(_PLUGIN.path..'/'..name..'.lua') end

local function photo(ai,override,isVideo)
    local props={aiIntent=ai,aiIntentEvidence='Original rationale',intentOverride=override or '',
        photographicIntent=override or ai,photographicIntentSource=override and 'Manual' or 'AI'}
    return {props=props,getRawMetadata=function(_,key) if key=='isVideo' then return isVideo end end,
        getPropertyForPlugin=function(_,_,key) return props[key] end,
        setPropertyForPlugin=function(_,_,key,value) props[key]=value end}
end
local a=photo('Photographic work')
local b=photo('Reference photograph','Personal snapshot')
local video=photo('Photographic work',nil,true)
local catalogue={}
local active=a
local refreshing,writes,shown=0,0,0
function catalogue:getTargetPhoto() return active end
function catalogue:getTargetPhotos() return {a,b,video} end
function catalogue:withWriteAccessDo(_,fn) writes=writes+1;fn();return 'executed' end
sdk.LrApplication={activeCatalog=function() return catalogue end}
local real=dofile
function dofile(path)
    if path:match('/QualityIndex.lua$') then return {refresh=function(cat,list)
        assert(cat==catalogue and #list>0)
        for _,p in ipairs(list) do assert(p==a or p==b) end
        refreshing=refreshing+1
    end} end
    return real(path)
end
local editor=mod('PhotographicIntentDialog')
local choice,result,during
sdk.LrDialogs.presentModalDialog=function(d)
    shown=shown+1
    assert(d.contents.bind_to_object.choice=='keep')
    if choice then d.contents.bind_to_object.choice=choice end
    if during then during() end
    return result or 'ok'
end
editor.show()
assert(writes==0 and refreshing==0 and shown==1)
choice='Reference photograph'; result='cancel'
editor.show({a,b,video})
assert(writes==0 and a.props.photographicIntent=='Photographic work')
result=nil
editor.show({a,b,video})
assert(writes==1 and refreshing==1)
assert(a.props.photographicIntent=='Reference photograph' and a.props.photographicIntentSource=='Manual')
assert(b.props.photographicIntent=='Reference photograph' and video.props.photographicIntent=='Photographic work')
assert(a.props.aiIntent=='Photographic work' and a.props.aiIntentEvidence=='Original rationale')
choice=''
local resumed=false
editor.show({a},function() resumed=true end)
assert(resumed and a.props.photographicIntent=='Photographic work' and a.props.intentOverride==''
    and a.props.photographicIntentSource=='AI' and b.props.intentOverride=='Reference photograph')
choice='Undetermined'
during=function() a.props.aiIntentEvidence='Changed externally' end
editor.show({a,b})
assert(alerts[#alerts][3]=='critical' and a.props.intentOverride=='' and b.props.intentOverride=='Reference photograph')
during=nil
active=nil
local opened=shown
editor.show()
assert(shown==opened and alerts[#alerts][3]=='info')
dofile=real

local rules=mod('ManagedSmartCollectionRules')
local layout=mod('CollectionLayout')
local spec=mod('ValidationRules')
assert(rules.same(spec['Photo Shoot Agent / 01 - Workflow / 04 - Ready for Use'],rules.workflow[4][2]))
assert(rules.same(spec['Photo Shoot Agent / 03 - AI Ratings / 5 stars'],rules.ratings[1][2]))
local id=0
local function nextId() id=id+1;return id end
local function collectionSet(name,parent)
    local children,sets={},{}
    local set={children=children,sets=sets,localIdentifier=nextId()}
    function set:getName() return name end
    function set:getChildCollections() return children end
    function set:getChildCollectionSets() return sets end
    if parent then parent.sets[#parent.sets+1]=set end
    return set
end
catalogue=collectionSet('Catalogue')
function catalogue:withWriteAccessDo(_,fn) writes=writes+1;fn();return 'executed' end
function catalogue:createCollectionSet(name,parent) return collectionSet(name,parent or self) end
function catalogue:createSmartCollection(name,rule,parent)
    local c={rule=rule,localIdentifier=nextId()}
    function c:getName() return name end
    function c:isSmartCollection() return true end
    function c:getSearchDescription() return self.rule end
    function c:setSearchDescription(nextRule) self.rule=nextRule end
    local current=parent
    function c:setParent(target)
        for i,view in ipairs(current.children) do
            if view==self then table.remove(current.children,i);break end
        end
        target.children[#target.children+1]=self
        current=target
    end
    function c:delete()
        assert(self.allowDelete,'Tidy-up deleted an unexpected collection')
        for i,view in ipairs(current.children) do
            if view==self then table.remove(current.children,i);return end
        end
        error('Collection already deleted')
    end
    parent.children[#parent.children+1]=c
    return c
end
local root=collectionSet('Photo Shoot Agent',catalogue)
local workflow=collectionSet(layout.groups.Workflow,root)
local ratings=collectionSet(layout.groups['AI Ratings'],root)
local unrelated=collectionSet('My portfolio',catalogue)
local legacy=rules.workflow[4][3][1]
local ready=catalogue:createSmartCollection(rules.workflow[4][1],{combine=legacy.combine,legacy[3],legacy[1],legacy[2]},workflow)
local customRule={combine='intersect',{criteria='rating',operation='>=',value=5}}
local custom=catalogue:createSmartCollection(rules.workflow[2][1],customRule,workflow)
local personal=catalogue:createSmartCollection(rules.ratings[1][1],customRule,unrelated)
local standardRating=catalogue:createSmartCollection(rules.ratings[1][1],rules.ratings[1][3][1],ratings)
local readyId,standardRatingId=ready.localIdentifier,standardRating.localIdentifier
local run=mod('ManagedCollectionUpgrade').run
local previews=0
local apply,mutate
sdk.LrDialogs.confirm=function(_,summary)
    previews=previews+1
    assert(summary:find('Ready for Use',1,true) and summary:find('manual review',1,true))
    if mutate then mutate() end
    return apply and 'ok' or 'cancel'
end
local before=writes
run()
assert(writes==before and #workflow.children==2)
apply=true
mutate=function() ready:setSearchDescription(customRule) end
run()
assert(alerts[#alerts][3]=='critical' and ready.rule==customRule and #workflow.children==2)
ready:setSearchDescription(legacy)
mutate=nil
run()
assert(ready.localIdentifier==readyId and rules.same(ready.rule,rules.workflow[4][2]))
assert(standardRating.localIdentifier==standardRatingId and rules.same(standardRating.rule,rules.ratings[1][2]))
assert(custom.rule==customRule and personal.rule==customRule and #unrelated.children==1)
assert(#workflow.children==#rules.workflow and #ratings.children==#rules.ratings and alerts[#alerts][3]=='info')
local finished=writes
run()
assert(writes==finished and previews==3)
print('Manual photographic intent, restoring AI, and managed collection tidy-up passed')

-- Exercise the preview and apply against an already consolidated catalogue.
local review=collectionSet(layout.groups.Review,root)
local outstanding=catalogue:createSmartCollection(rules.review[1][1],rules.review[1][2],review)
local proposed=catalogue:createSmartCollection(rules.review[2][1],rules.review[2][2],review)
local conflicts=catalogue:createSmartCollection(rules.review[3][1],customRule,review)
local identification=catalogue:createSmartCollection(rules.review[4][1],rules.review[4][2],review)
local shortlist=layout.find(ratings,'Four stars and above',false)
local editedBetween=false
local moveChoice,viewText
sdk.LrDialogs.presentModalDialog=function(d)
    assert(d.title=='Preview a simpler Collections panel')
    viewText=d.contents[2][1].title
    assert(viewText:find('Outstanding Issues',1,true) and viewText:find('Four stars and above',1,true))
    if editedBetween then proposed:setSearchDescription(customRule) end
    return moveChoice
end
local health=collectionSet(layout.groups.Health,root)
local healthRules=mod('ValidationRules')
local function healthRule(name) return healthRules['Photo Shoot Agent / 06 - Catalogue Health / '..name] end
local approximate=catalogue:createSmartCollection('Approximate GPS',healthRule('Approximate GPS'),health)
local missing=catalogue:createSmartCollection('Missing Location',healthRule('Missing Location'),health)
local custom=catalogue:createSmartCollection('Without Keywords',customRule,health)
local starting=writes
moveChoice='cancel'
mod('CompactSmartCollections')
assert(writes==starting and not layout.find(review,'Issue types',true))
assert(viewText:find('Issue types',1,true) and viewText:find('Individual star ratings',1,true))
assert(viewText:find('Metadata Conflicts',1,true) and viewText:find('Kept in place',1,true))
moveChoice='ok'
editedBetween=true
mod('CompactSmartCollections')
assert(alerts[#alerts][3]=='critical' and not layout.find(review,'Issue types',true))
assert(layout.find(ratings,'5 stars',false)==standardRating)
editedBetween=false
proposed:setSearchDescription(rules.review[2][2])
mod('CompactSmartCollections')
local issues=assert(layout.find(review,'Issue types',true))
local bands=assert(layout.find(ratings,'Individual star ratings',true))
assert(layout.find(review,outstanding:getName(),false)==outstanding and layout.find(review,conflicts:getName(),false)==conflicts)
assert(layout.find(issues,proposed:getName(),false)==proposed and layout.find(issues,identification:getName(),false)==identification)
assert(layout.find(ratings,shortlist:getName(),false)==shortlist and #bands.children==5)
assert(layout.find(bands,'5 stars',false)==standardRating and standardRating.localIdentifier==standardRatingId)
assert(layout.referencePath('Photo Shoot Agent / 03 - AI Ratings / Individual star ratings / ','5 stars')
    =='Photo Shoot Agent / 03 - AI Ratings / 5 stars')
assert(layout.referencePath('Photo Shoot Agent / 03 - AI Ratings / Individual star ratings / ','My own view')
    =='Photo Shoot Agent / 03 - AI Ratings / Individual star ratings / My own view')
local diagnostics=assert(layout.find(health,'Diagnostics',true))
assert(layout.find(diagnostics,'Approximate GPS',false)==approximate)
assert(layout.find(health,'Missing Location',false)==missing and layout.find(health,'Without Keywords',false)==custom)
assert(layout.managedView(health,'Health','Approximate GPS')==approximate)
assert(layout.referencePath('Photo Shoot Agent / 06 - Catalogue Health / Diagnostics / ','Approximate GPS')
    =='Photo Shoot Agent / 06 - Catalogue Health / Approximate GPS')
local after=writes
mod('CompactSmartCollections')
assert(writes==after and not viewText:find('move here',1,true))
-- Tidy-up continues to work inside the more compact layout and creates no duplicate.
run()
assert(writes==after and not layout.find(ratings,'5 stars',false))
print('Collection preview, stale plan, compaction, custom views and repeat runs passed')

local retired=rules.redundantWorkflowReview
local duplicate=catalogue:createSmartCollection(retired[1],retired[2],workflow)
duplicate.allowDelete=true
local sameName=catalogue:createSmartCollection(retired[1],retired[2],unrelated)
local confirmed,replaced=false,false
local confirmationCount=0
sdk.LrDialogs.confirm=function(_,summary)
    confirmationCount=confirmationCount+1
    assert(summary:find('Outstanding Issues',1,true))
    if replaced then outstanding.rule=customRule end
    return confirmed and 'ok' or 'cancel'
end
mod('RetireRedundantCollections')
assert(confirmationCount==1 and layout.find(workflow,retired[1],false)==duplicate)
confirmed,replaced=true,true
mod('RetireRedundantCollections')
assert(alerts[#alerts][3]=='critical' and confirmationCount==2 and layout.find(workflow,retired[1],false)==duplicate)
mod('RetireRedundantCollections')
assert(confirmationCount==2)
outstanding.rule=rules.review[1][2]
duplicate.rule=customRule
mod('RetireRedundantCollections')
assert(confirmationCount==2)
duplicate.rule=retired[3][1]
replaced=false
mod('RetireRedundantCollections')
assert(confirmationCount==3 and not layout.find(workflow,retired[1],false))
assert(layout.find(unrelated,retired[1],false)==sameName and layout.find(review,rules.review[1][1],false)==outstanding)
run()
assert(not layout.find(workflow,retired[1],false),'Upgrades should not recreate the redundant collection')
print('Redundant workflow removal validates the replacement, preserves custom views and does not recreate the duplicate')
