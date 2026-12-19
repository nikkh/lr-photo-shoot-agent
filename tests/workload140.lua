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
 local raw={pickStatus=pick or 1,colorNameForLabel='green',keywords=keywords,gps=point}
 local props={gpsAssigned=assigned,reviewStatus=issues and 'Review required' or 'Complete',reviewIssueLedger=type(issues)=='table' and ledger.pack(issues) or issues}
 return {localIdentifier=id,getPropertyForPlugin=function(_,_,k) return props[k] end,getRawMetadata=function(_,k) return raw[k] end,getFormattedMetadata=function(_,k) if k=='title' then return '=formula' end end}
end
local photos={
 photo(1,place,nil,nil,{issue('a'),issue('b'),issue('c',nil,'Approved')}),
 photo(2,place,nil,nil,{issue('d')}),
 photo(3,place,gps,nil,{issue('e','~WHAT|~Objects|kitchen|Cup')}),
 photo(4,place,gps,'52.000000,-2.000000'),
 photo(5,place,gps,'51.000000,-2.000000'),
 photo(6,{},nil,nil,''),
 photo(7,{town,kw('Other',eng)},nil,nil,'broken'),
 photo(8,place,nil,nil,{issue('f')},-1)
}
local cat={getPath=function() return 'test' end,getAllPhotos=function() return photos end}
local g,r,n,m=w.scan(cat,function() end)
assert(n==4 and m==5 and #g==3 and #r==7)
assert(g[1][2]==2 and g[1][3]=='Missing GPS - Resolvable' and g[1][4]==1 and g[1][5]==1 and g[1][6]==52 and g[1][9]==1 and g[1][10]==1 and g[1][14]=='test')
assert(r[1][23]==2 and r[1][25]==3 and r[1][27]==2)
assert(r[#r][5]=='No' and r[#r][27]==0)
local warnings={}
for _,v in ipairs(r) do warnings[v[21]]=true;assert(w.csv(v,#w.review):find("'=formula",1,true)) end
assert(warnings['Legacy summary'] and warnings['Unreadable ledger'])
for _,v in ipairs(g) do assert(w.csv(v,#w.gps)) end
assert(w.csv({'a"b','-2'},2)=='"a""b","-2"\r\n')
print('Workload grouping and CSV tests passed')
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
dofile(_PLUGIN.path..'/ExportWorkload.lua')
assert(report,message)
local root=report:match('^(.*)/GPS%-')
for _,file in ipairs({report,(report:gsub('/GPS%-','/Review-'))}) do
 local f=assert(io.open(file,'rb'));local data=f:read('*a');f:close()
 assert(data:find('Town') and #data>200);assert(os.remove(file))
end
assert(fs.rmdir(root))
cancel=true;report=nil
dofile(_PLUGIN.path..'/ExportWorkload.lua')
assert(not report and message:find('cancelled'))
assert(fs.rmdir(tmp))
print('Paired export and cancellation passed')
