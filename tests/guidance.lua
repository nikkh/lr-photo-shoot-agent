local fs=dofile('tests/support/filesystem.lua')
-- Exercise the real classification preflight against a minimal catalogue.
_PLUGIN={path='ShootAgent.lrplugin'}
local dir=os.tmpname()
os.remove(dir)
assert(fs.mkdir(dir))
local paths={}
function import(name)
    if name=='LrPathUtils' then return {child=function(a,b)return a..'/'..b end} end
    if name=='LrPrefs' then return {prefsForPlugin=function()return {} end} end
    if name=='LrFileUtils' then return {exists=function(path)return paths[path] end} end
    return {}
end
local function put(name,data)
    local path=dir..'/'..name
    paths[path]='file'
    local f=assert(io.open(path,'wb'));f:write(data..'\n');f:close()
end
local function source(name)
    local f=assert(io.open(_PLUGIN.path..'/'..name..'.lua'))
    local s=f:read('*a');f:close();return s
end
local validate=assert((loadstring or load)(source('ResultImport'):match('^(.-)function M.run')..'return validate'))()
local a=dofile(_PLUGIN.path..'/Assessment.lua')
local model=dofile(_PLUGIN.path..'/StudioModel.lua')
local p={localIdentifier=1,uuid='u',pickStatus=1,colorNameForLabel='none',rating=4}
local fields={classifiedBatch='old',editingGuidance='Old advice'}
function p:getPropertyForPlugin(_,k)return fields[k] end
function p:setPropertyForPlugin(_,k,v)fields[k]=v end
function p:getRawMetadata(k)return self[k] end
function p:getFormattedMetadata(k) if k=='label' then return self.label end; return '' end
local cat={getKeywords=function()return {} end,getAllPhotos=function()return {p} end}
put('COMPLETE.txt','')
put('keywords.csv','KeywordPath,IncludeOnExport')
put('assignments.csv','PhotoID,KeywordPath')
put('result-keywords.csv','PhotoID,KeywordPath')
put('classification-state.csv','PhotoID,classifiedBatch,batchHistory,reviewStatus,reviewCategories,reviewReasons,proposedKeywords\n1,old,,,,,')
put('results.csv','SchemaVersion,BatchID,PhotoID,PhotoUUID,Title,Caption,Rating,ReviewCategories,ReviewReasons,ProposedKeywords\n2,new,1,u,New title,,,,,')
local function batch(guided,tip,coords,exportedRating)
    put('manifest.csv','Key,Value\nSchemaVersion,1\nBatchID,new\nAssessmentRubric,pilot-2'..(guided and '\nEditingGuidanceSchema,1' or ''))
    put('metadata.csv','PhotoID,PhotoUUID,Filename,VirtualCopy,CaptureDate,Camera,Lens,FocalLength,Aperture,ShutterSpeed,ISO,FileType,Rating,Title,Caption,Latitude,Longitude,PreviewPath,Status'..(guided and ',GuidanceStage' or '')..'\n1,u,stage.cr3'..string.rep(',',10)..(exportedRating or '4')..',,,'..(coords or ',')..',1.jpg,EXPORTED'..(guided and ','..model.stage(p) or ''))
    local names=guided and a.guidedFields or a.fields
    local vals={'1'}
    for _,k in ipairs(names) do vals[#vals+1]=fields[k] or '' end
    put('assessment-state.csv','PhotoID,'..table.concat(names,',')..'\n'..table.concat(vals,','))
    put('result-assessments.csv',(guided and a.guidedHeader or a.header)..'\n1,u,new,pilot-2,8,7,6,8,7,Clear subject'..(guided and ','..tip or ''))
end
local function run()return validate(dir,cat)[1] end
batch(true,'Keep the framing.',nil,'')
p.rating=0; assert(run().photo==p)
p.rating=3
local ratingValid,ratingError=pcall(run)
assert(not ratingValid and ratingError:find('stage.cr3: Lightroom star rating',1,true))
batch(true,'Keep the framing.',nil,'0')
p.rating=nil; assert(run().photo==p)
p.rating=4

batch(true,'Crop the empty space.','53.416064466585,-1.0606695317217')
p.gps={latitude=53.416064,longitude=-1.060670}
assert(run().photo==p and p.gps.latitude==53.416064 and p.gps.longitude==-1.060670)
local function scoped(allowed) return validate(dir,cat,nil,nil,nil,allowed) end
assert(#scoped({['1']=true,['2']=true})==1)
local inScope,scopeError=pcall(scoped,{['2']=true})
assert(not inScope and scopeError:find('outside the dashboard selection',1,true))
local function rejectGPS(gps)
    p.gps=gps
    local ok,err=pcall(run)
    assert(not ok and err:find('stage.cr3',1,true) and err:find('At export:',1,true) and err:find('In Lightroom:',1,true))
end
rejectGPS({latitude=53.416066,longitude=-1.060670})
rejectGPS({latitude=53.416064,longitude=-1.060668})
rejectGPS(nil)
batch(true,'Crop the empty space.')
rejectGPS({latitude=0,longitude=0})
p.gps=nil
batch(false)
a.write(p,run().assessment,'today')
assert(fields.editingGuidance=='Old advice')
for _,tip in ipairs({'','   ',string.rep('x',481)}) do
    batch(true,tip);assert(not pcall(run))
end
batch(true,'Crop the bright left edge to isolate the subject.')
fields.editingGuidance='Changed';assert(not pcall(run));fields.editingGuidance='Old advice'
p.colorNameForLabel='green';assert(not pcall(run));p.colorNameForLabel='none'
local e=run()
assert(e.previously and not e.eligible and e.result.Title=='New title')
a.write(p,e.assessment,'today')
assert(fields.editingGuidance:match('^Crop') and p.rating==4)
for _,label in ipairs({'yellow','green'}) do
    p.colorNameForLabel=label
    assert(model.stage(p)=='Constructive critique')
    batch(true,'Reduce the highlights on the wall to draw attention to the face.')
    local nextPlan=run()
    assert(nextPlan.eligible and nextPlan.assessment.aiScore==e.assessment.aiScore)
    a.write(p,nextPlan.assessment,'today')
    assert(fields.editingGuidance:match('^Reduce'))
end
p.colorNameForLabel='red';batch(true,'');assert(not run().eligible)
for _,c in ipairs({'blue','purple','custom','white','grey','gray',''}) do
    p.colorNameForLabel=c;p.label='Custom'
    batch(true,'')
    local plan=run()
    assert(not plan.eligible and plan.assessment.editingGuidance==nil)
    if c=='blue' or c=='purple' then
        p.label='';assert(model.stage(p)=='Other label')
    end
end
p.colorNameForLabel=nil;p.label=''
assert(model.stage(p)=='Editing advice')
for _,c in ipairs({'','gray','grey','none'}) do
    p.colorNameForLabel=c
    batch(true,'Crop the left edge.')
    assert(not run().eligible)
end
p.colorNameForLabel='blue'
batch(true,'Take a little off the top.')
assert(not pcall(run))
put('manifest.csv','Key,Value\nPluginVersion,2.0.0.14\nSchemaVersion,1\nBatchID,new\nAssessmentRubric,pilot-2\nEditingGuidanceSchema,1')
assert(run().assessment.editingGuidance==nil)
p.colorNameForLabel='grey'
assert(run().assessment.editingGuidance=='Take a little off the top.')
p.colorNameForLabel='yellow';assert(not pcall(run))
p.colorNameForLabel='gray'
p.label=''
local originalRaw=p.getRawMetadata
function p:getRawMetadata(k)
    assert(k~='label','Label text is formatted metadata')
    return originalRaw(self,k)
end
assert(model.stage(p)=='Editing advice' and model.stage(p,'raw')=='Other label')
batch(true,'Crop the marquee.')
local metadata=assert(io.open(dir..'/metadata.csv','rb'))
local oldMetadata=metadata:read('*a'):gsub(',Editing advice\n',',Other label\n')
metadata:close()
put('metadata.csv',oldMetadata:sub(1,-2))
put('result-assessments.csv',a.guidedHeader..'\n1,u,new,pilot-2,8,7,6,8,7,Clear subject,')
local manifest='Key,Value\nPluginVersion,2.0.0.'
local tail='\nSchemaVersion,1\nBatchID,new\nAssessmentRubric,pilot-2\nEditingGuidanceSchema,1'
put('manifest.csv',manifest..'24'..tail)
assert(run().assessment.editingGuidance==nil)
put('manifest.csv',manifest..'25'..tail)
assert(not pcall(run))
local originalFormatted=p.getFormattedMetadata
function p:getFormattedMetadata(k)
    assert(k~='label','Lightroom does not supply label text for this grey photo')
    return originalFormatted(self,k)
end
assert(model.stage(p)=='Editing advice' and model.stage(p,'formatted')=='Other label')
assert(run().assessment.editingGuidance==nil)
put('manifest.csv',manifest..'26'..tail)
assert(not pcall(run))
local current=dofile(_PLUGIN.path..'/Info.lua').VERSION
local currentVersion=string.format('%d.%d.%d.%d',current.major,current.minor,current.revision,current.build)
for _,version in ipairs({'2.0.0.0',currentVersion}) do
    put('metadata.csv',oldMetadata:sub(1,-2))
    put('manifest.csv','Key,Value\nPluginVersion,'..version..tail)
    assert(not pcall(run),'Current label rules must reject an obsolete grey-label stage')
    batch(true,'Crop the marquee.')
    put('manifest.csv','Key,Value\nPluginVersion,'..version..tail)
    assert(run().assessment.editingGuidance=='Crop the marquee.')
end
p.getRawMetadata=originalRaw
p.getFormattedMetadata=originalFormatted

for path in pairs(paths) do os.remove(path) end
assert(fs.rmdir(dir))
assert(not source('ProcessPhotos'):find('CreativeExport'))
print('Classification guidance, stale data, label stages and legacy imports passed')
