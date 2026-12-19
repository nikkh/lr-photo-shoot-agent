local fs=dofile('tests/support/filesystem.lua')
_PLUGIN={path='ShootAgent.lrplugin'}
local ref={latitude=52,longitude=-2,radiusKm=1,source='test'}
local sdk={LrPathUtils={child=function(a,b) return a..'/'..b end},LrPrefs={prefsForPlugin=function() return {geoQualityReferences={test={['~WHERE|England|Town']=ref}}} end},LrTasks={pcall=pcall,yield=function() end}}
function import(n) return sdk[n] or {} end
local w=dofile(_PLUGIN.path..'/Workload.lua')
local ledger=dofile(_PLUGIN.path..'/ReviewIssues.lua')
local function kw(name,parent)
 return {getName=function() return name end,getParent=function() return parent end,getAttributes=function() return {} end}
end
local eng=kw('England',kw('~WHERE'))
local town=kw('Town',eng)
local place={town,eng}
local gps={latitude=52,longitude=-2}
local function issue(k,path,status)
 return {key=k,category='New keyword',reason='check',proposed=path or '~WHAT|~Objects|cup',status=status or 'Open'}
end
local function photo(id,keywords,point,assigned,issues,pick)
 local raw={dateTimeOriginalISO8601="2026-10-01T10:"..string.format("%02d",id)..":00",pickStatus=pick or 1,colorNameForLabel='green',keywords=keywords,gps=point}
 local props={gpsAssigned=assigned,reviewStatus=issues and 'Review required' or 'Complete',reviewIssueLedger=type(issues)=='table' and ledger.pack(issues) or issues}
 return {localIdentifier=id,getPropertyForPlugin=function(_,_,k) return props[k] end,getRawMetadata=function(_,k) return raw[k] end,getFormattedMetadata=function(_,k) if k=='title' then return '=formula' end end}
end
local e=dofile(_PLUGIN.path..'/GeographicEvidence.lua')
local other={kw('City',eng)}
local wrong={latitude=53,longitude=-1}
local review=issue('a','~WHERE|England')
review.incorrect='~WHERE|Other'
local photos={photo(1,place,gps),photo(2,place,wrong),photo(3,other,wrong),photo(4,place,nil,nil,{review}),
 photo(5,place,{latitude=51,longitude=-2},'51.000000,-2.000000'),photo(6,place,gps),photo(40,place),photo(41,{},nil,nil,nil,-1)}
local cat={getPath=function() return 'test' end,getAllPhotos=function() return photos end}
local rows,n,m=e.scan(cat,function() end)
assert(#rows==8 and n==2 and m==2)
local r={}
for _,v in ipairs(rows) do r[tonumber(v[1])]=v;assert(w.csv(v,#e.header)) end
assert(r[4][12]=='1' and r[4][13]==180 and r[4][14]=='6' and r[4][15]==120)
assert(r[4][25]:find('More specific path present'))
assert(r[2][10]==2 and r[3][12]=='' and r[40][12]=='' and r[5][11]=='Adjusted or approximate')
assert(r[8]==nil and r[41][5]=='[No path]')
local tmp=os.tmpname()
os.remove(tmp)
assert(fs.mkdir(tmp))
local cleanup,report,message,cancel
sdk.LrApplication={activeCatalog=function() return cat end}
sdk.LrTasks.startAsyncTask=function(f) f() end
sdk.LrDialogs={runOpenPanel=function() return {tmp} end,message=function(_,m) message=m end}
sdk.LrUUID={generateUUID=function() return 'mock140' end}
sdk.LrProgressScope=function() local function noop() end;return {isCanceled=function() return cancel end,setCancelable=noop,setPortionComplete=noop,setCaption=noop,done=noop} end
sdk.LrFunctionContext={callWithContext=function(_,fn)
 local ok,e=pcall(fn,{addCleanupHandler=function(_,f) cleanup=f end})
 if cleanup then cleanup();cleanup=nil end
 assert(ok,e)
end}
sdk.LrFileUtils={exists=fs.exists,createAllDirectories=fs.mkdir,move=os.rename,delete=os.remove}
sdk.LrShell={revealInShell=function(p) report=p end}
dofile(_PLUGIN.path..'/ExportEvidence.lua')
assert(report,message)
local f=assert(io.open(report,'rb'));local data=f:read('*a');f:close()
assert(data:find('More specific path present') and data:find('CaptureISO'))
assert(os.remove(report))
cancel=true;report=nil
dofile(_PLUGIN.path..'/ExportEvidence.lua')
assert(not report and message:find('cancelled'))
assert(fs.rmdir(tmp))
print('Evidence export passed')
