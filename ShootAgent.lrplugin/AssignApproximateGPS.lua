local M={}
local Paths=import 'LrPathUtils'
local Dialogs=import 'LrDialogs'
local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local geo=dofile(Paths.child(_PLUGIN.path,'GeoQuality.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'GeoQualityPolicy.lua'))
local ready=dofile(Paths.child(_PLUGIN.path,'QualityEligibility.lua')).ready
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
function M.run(catalog,photos,stage)
    stage=stage or function() end
    local refs=geo.references(catalog)
    local plan,targets,counts={},{},{}
    for i,p in ipairs(photos) do
        if i%100==0 then stage('Checking GPS '..i..' of '..#photos,50+math.floor(12*i/#photos)) end
        if ready(p) and not policy.coordinate(p:getRawMetadata('gps')) then
            local status,_,path,ref=geo.candidate(p,refs)
            if status=='Missing GPS - Resolvable' then
                plan[#plan+1]={photo=p,path=path,coordinate=policy.reference(ref),source=ref.source}
                targets[#targets+1]=p
                counts[path]=(counts[path] or 0)+1
            end
        end
    end
    if #plan==0 then return 0 end
    local lines={}
    for path,count in pairs(counts) do lines[#lines+1]=path..': '..count end
    table.sort(lines)
    stage('Waiting for GPS decision',62)
    if Dialogs.confirm('Assign approximate GPS?',#plan..' picked green stills without GPS. Existing positions untouched. Coordinates are approximate, not capture locations.\n'..table.concat(lines,'\n'),'Assign','Skip')~='ok' then return 0 end
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local dest=Dialogs.runOpenPanel{title='Choose GPS recovery journal destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not dest then return 0 end
        root=dest[1]
    end
    stage('Preparing GPS recovery journal',63)
    local journal=recovery.prepare(root,targets,'Assign approximate GPS')
    stage('Checking and assigning approved GPS positions',65)
    layout.gate(catalog,'Assign approximate GPS',function()
        recovery.verifyBefore(journal)
        local live=geo.references(catalog)
        for _,e in ipairs(plan) do
            local status,_,path,ref=geo.candidate(e.photo,live)
            assert(ready(e.photo) and not policy.coordinate(e.photo:getRawMetadata('gps')) and status=='Missing GPS - Resolvable' and path==e.path and policy.reference(ref)==e.coordinate and ref.source==e.source,'GPS plan changed')
        end
        for _,e in ipairs(plan) do
            e.photo:setRawMetadata('gps',assert(policy.decode(e.coordinate)))
            e.photo:setPropertyForPlugin(_PLUGIN,'gpsAssigned',e.coordinate)
            e.photo:setPropertyForPlugin(_PLUGIN,'gpsStatus','Approximate GPS')
            e.photo:setPropertyForPlugin(_PLUGIN,'gpsEvidence',e.path..' — '..e.source)
        end
    end)
    stage('Verifying GPS positions',68)
    for _,e in ipairs(plan) do assert(policy.coordinate(e.photo:getRawMetadata('gps'))==e.coordinate,'GPS readback mismatch; inspect before retrying') end
    recovery.finish(journal)
    return #plan
end
return M

