-- Run from repository root with Lua 5.1+ or texlua. No Lightroom access.
local original=dofile
local dir='ShootAgent.lrplugin/'
local policy=original(dir..'QualityPolicy.lua')
local root='~WHAT|~Objects'
local vehicle=root..'|vehicle'
local car=vehicle..'|car'
local sports=car..'|sports car'
local truck=vehicle..'|truck'
local function set(...)
    local t={}
    for _,v in ipairs({...}) do t[v]=true end
    return t
end
local final=set(vehicle,car,sports,truck,'~WHERE|Italy','~WHERE|Italy|Rome')
local auto=set(car,sports)
local skip=policy.suppress(final,{},auto,{})
assert(skip[vehicle] and skip[car] and not auto[car] and auto[sports] and final[sports] and final[truck] and final['~WHERE|Italy'])
assert(policy.suppress(set(car,sports),set(sports),{},{} )[car])
assert(not policy.suppress(set(car,sports),set(car),{},{} )[car])
assert(not policy.suppress(set(car,sports),{},{},{{replacement=car}})[car])
assert(not policy.suppress(set(car,car..'pet'),{},{},{})[car])
assert(not policy.suppress(set(car,car..'|~Pets|dog'),{},{},{})[car])
local idx,ids={},{}
local function keyword(path)
    local id=tostring(#ids+1)..path
    local k={localIdentifier=id}
    idx[path]={id=id,keyword=k,children=1}
    ids[id]=path
    return k
end
local a,b,c,d,o=keyword(vehicle),keyword(car),keyword(sports),keyword(truck),keyword(root)
local _,detail=policy.parents(idx,set(root),{},'')
assert(detail:find('no direct descriptive descendant'))
local function photo(i,list)
    local p={localIdentifier=i,keywords=list,pickStatus=1,colorNameForLabel='green'}
    function p:getRawMetadata(key)return self[key] end
    function p:getFormattedMetadata()return 'test,'..i end
    function p:getPropertyForPlugin(_,key)return self[key] end
    function p:setPropertyForPlugin(_,key,v)self[key]=v end
    function p:removeKeyword(k)
        for j,v in ipairs(self.keywords) do if v==k then table.remove(self.keywords,j);return end end
        error('unexpected removal')
    end
    return p
end
local p=photo(1,{o,a,b,c})
local other=photo(2,{a,d})
local ignored=photo(3,{a,b,c});ignored.pickStatus=0
local catalog={getTargetPhoto=function()return p end,getTargetPhotos=function()return {p}end,
 getAllPhotos=function()return {p,other,ignored}end}
local noop=function()end
local action,choice,all,abort,mutate,problem,finished,props
local folder=os.tmpname()
os.remove(folder)
-- Keep preview in the working directory with a unique temporary name.
local id=folder:match('[^/]+$')
local report='Parent-review-'..id..'.csv'
local view={column=noop,static_text=noop,popup_menu=noop}
local sdk={LrTasks={pcall=pcall,startAsyncTask=function(fn)fn()end,yield=noop},
 LrApplication={activeCatalog=function()return catalog end},LrPathUtils={child=function(_,n)return n end},
 LrDialogs={confirm=function(title)
    if title=='Review parent keywords' then return all and 'other' or 'ok' end
    if mutate then other.keywords={a} end
    return abort and 'cancel' or 'ok'
 end,presentModalDialog=function()props.action=action;props.path=choice;return 'ok' end,
 runOpenPanel=function()return {'.'}end,message=function(_,msg,kind)if kind=='critical' then problem=msg end end},
 LrView={osFactory=function()return view end,bind=noop},LrBinding={makePropertyTable=function()props={};return props end},
 LrFunctionContext={callWithContext=function(_,fn)fn({})end},LrUUID={generateUUID=function()return id end},
 LrProgressScope=function()return {setCancelable=noop,isCanceled=noop,setPortionComplete=noop,setCaption=noop,done=noop}end}
import=function(k)return sdk[k]end
_PLUGIN={}
local function call(_,fn)fn()end
local modules={['QualityPolicy.lua']=policy,['QualityEligibility.lua']=original(dir..'QualityEligibility.lua'),
 ['CollectionLayout.lua']={gate=function(_,_,fn)fn()end},['MigrationGuard.lua']={run=call},
 ['RecoveryJournal.lua']={prepare=function(_,targets)return {path='mock',targets=targets}end,verifyBefore=noop,
 finish=function(j)finished=#j.targets end}}
dofile=function(n)return assert(modules[n],n)end
local q=original(dir..'QualityIndex.lua')
modules['QualityIndex.lua']=q
q.build=function()return idx,ids end
q.overrides=function()return {}end
local function run(mode,path)
    action,choice,problem,finished=mode,path,nil,nil
    original(dir..'ReviewParentAssignments.lua')
    os.remove(report)
    if mutate then assert(problem and problem:find('changed'),problem) else assert(not problem,problem) end
end
run('keep',car)
assert(p.qualityParentDetails:find('kept by reviewer') and p.qualityParentFlags:find('redundantparent'))
local saved=p.parentExceptions
local flags=policy.parents(idx,set(car,sports),{},'',nil,nil,nil,saved)
assert(not flags:find('redundantparent'))
local extra=car..'|estate';keyword(extra)
assert(policy.parents(idx,set(car,sports,extra),{},'',nil,nil,nil,saved):find('redundantparent'))
run('reset',car)
assert(p.parentExceptions=='')
all=true;abort=true;run('remove','*')
assert(#p.keywords==4 and not finished)
abort=false;mutate=true;run('remove','*')
assert(#p.keywords==4 and not finished)
mutate=false;other.keywords={a,d}
run('remove','*')
assert(finished==2 and #p.keywords==2 and p.keywords[1]==o and p.keywords[2]==c and other.keywords[1]==d and #ignored.keywords==3)
assert(not p.qualityParentFlags:find('redundantparent') and p.qualityParentFlags:find('organisationparent'))
print('Parent policy and mock review passed')
