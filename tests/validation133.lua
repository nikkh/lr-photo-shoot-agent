-- Run in a separate Lua process from release root.
_PLUGIN={path='ShootAgent.lrplugin'}
local sdk={LrPathUtils={child=function(a,b) return a..'/'..b end},LrPrefs={prefsForPlugin=function() return {} end}}
function import(n) return assert(sdk[n],n) end
local rules=dofile(_PLUGIN.path..'/ValidationRules.lua')
local function kw(id,name,...)
 local children={...}
 return {localIdentifier=id,getName=function() return name end,getChildren=function() return children end,getAttributes=function() return {} end}
end
local bird=kw(3,'bird',kw(4,'robin'))
local plants=kw(5,'~Plants',kw(6,'flower'))
local root=kw(1,'~WHAT',kw(2,'~Animals',bird),plants)
local function photo(id,k,intent,colour,flags)
 local raw={isVideo=id==6,pickStatus=1,colorNameForLabel=colour or 'green',keywords=k and {k} or {}}
 local props={photographicIntent=intent or 'Photographic work',qualityParentFlags=flags,botanicalReview='Include'}
 return {localIdentifier=id,getRawMetadata=function(_,n) return raw[n] end,getPropertyForPlugin=function(_,_,n) return props[n] end}
end
local photos={photo(1,bird),photo(2,bird,'Reference photograph'),photo(3,plants),photo(4,nil),photo(5,bird,nil,'yellow'),photo(6,nil),photo(7,plants:getChildren()[1]),photo(8,bird,nil,nil,'identifybird audited directparent unresolvedparent')}
local function node(name,sets,collections)
 return {getName=function() return name end,getChildCollectionSets=function() return sets or {} end,getChildCollections=function() return collections or {} end}
end
local function collection(name,list)
 return {getName=function() return name end,isSmartCollection=function() return true end,getPhotos=function() return list end,getSearchDescription=function() local d=rules['Photo Shoot Agent / 06 - Catalogue Health / '..name]; if name=='Missing Subject' then return {combine=d.combine,d[4],d[3],d[2],d[1]} end; return d end}
end
local health=node('06 - Catalogue Health',nil,{collection('Missing Subject',{photos[4]}),collection('Organisational Parent Assignments',{photos[3]}),collection('Wildlife Identification Opportunities',{photos[8]}),collection('Botanical Identification Opportunities',{photos[7]})})
local cat=node('',{node('Photo Shoot Agent',{health})})
function cat:getAllPhotos() return photos end
function cat:getKeywords() return {root} end
function cat:getPath() return 'test' end
local cleanup,report,msg
sdk.LrApplication={activeCatalog=function() return cat end}
sdk.LrFileUtils={move=os.rename,delete=os.remove,exists=function(p) local f=io.open(p); if f then f:close();return true end end}
sdk.LrTasks={startAsyncTask=function(f) f() end,pcall=pcall,yield=function() end}
sdk.LrDialogs={runOpenPanel=function() return {'.'} end,message=function(_,m) msg=m end}
sdk.LrFunctionContext={callWithContext=function(_,f) f({addCleanupHandler=function(_,c) cleanup=c end});cleanup() end}
sdk.LrProgressScope=function() local function noop() end;return {isCanceled=noop,setCancelable=noop,setPortionComplete=noop,setCaption=noop,done=noop} end
sdk.LrUUID={generateUUID=function() return 'mock133' end}
sdk.LrShell={revealInShell=function(p) report=p end}
dofile(_PLUGIN.path..'/ValidateCollections.lua')
assert(report,msg)
assert(msg:find('33 reference rules',1,true),msg)
local rows={}
for s in io.lines(report) do if s:match('^"Photo"') or s:match('^"Video"') then rows[#rows+1]=s end end
os.remove(report)
assert(#rows==8)
for i,pattern in ipairs({'Membership mismatch','Outside Photographic Work','"Yes","Yes","Eligible"','"Yes","Yes","Eligible"','Not green','Skipped','"Yes","Yes","Eligible"','"Match"'}) do assert(rows[i]:find(pattern,1,true),rows[i]) end
assert(rows[1]:find('"Unknown","No qualifying calculated flag / Missing"',1,true))
assert(msg:find('1 membership differences',1,true),msg)
print('Read-only validation passed',msg)
