local real=dofile
local function noop() end
_PLUGIN={}
for _,n in ipairs({0,1,451}) do
 local photos={}
 for i=1,n do photos[i]={getRawMetadata=noop} end
 local started,done,percent,seen,updated=false,false,0,0,0
 local function active() assert(started and not done) end
 local sdk={
 LrTasks={startAsyncTask=function(fn) fn() end,pcall=pcall,yield=active},
 LrApplication={activeCatalog=function() return {getAllPhotos=function() return photos end} end},
 LrDialogs={confirm=function() active();return 'ok' end,message=function(_,msg,k) assert(k=='info',msg);assert(done) end},
 LrPathUtils={child=function(_,p)return p end},LrPrefs={prefsForPlugin=noop},
 LrFunctionContext={callWithContext=function(_,fn)fn({})end},
 LrProgressScope=function() assert(not started);started=true
 return {setCaption=active,setCancelable=noop,isCanceled=noop,setPortionComplete=function(_,x,y)active();assert(y==100 and x>=percent and x<=100);percent=x end,
 done=function()active();assert(percent==100 and updated==n);done=true end} end}
 import=function(k)return sdk[k]end
 local stub={run=function(_,fn)fn()end,configure=function() return true,{} end,build=noop,overrides=noop,ready=function()return true end,
 compute=function()return nil,nil,{}end,read=noop,intentCandidate=noop,allDirect=noop,references=noop,coordinate=noop,
 candidate=function()active();seen=seen+1 end,refresh=function(_,block)active();updated=updated+#block end}
 dofile=function(k)if k=='AssignApproximateGPS.lua' then return real('ShootAgent.lrplugin/'..k) end return stub end
 real('ShootAgent.lrplugin/CatalogueMaintenance.lua')
 assert(done and seen==n)
 print(n,'photos passed')
end
