local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local UUID=import 'LrUUID'
local prefs=import 'LrPrefs'.prefsForPlugin()
local assessment=dofile(Paths.child(_PLUGIN.path,'Assessment.lua'))
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
local function valid(a)
    if not assessment.supports(a.aiRubric) or a.aiAssessmentBatch=='' or a.aiAssessmentDate=='' then return nil end
    local ok,v=Tasks.pcall(function()
        return assessment.parse{RubricVersion=a.aiRubric,BatchID=a.aiAssessmentBatch,
            Composition=a.aiComposition,Focus=a.aiFocus,Exposure=a.aiExposure,
            Impact=a.aiImpact,Cleanliness=a.aiCleanliness,Rationale=a.aiRationale}
    end)
    if not ok or v.aiRating~=a.aiRating or v.aiScore~=a.aiScore then return nil end
    return tonumber(a.aiRating)
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local catalog=App.activeCatalog()
        local plan,missing,unchanged,stale={},0,0,0
        local up,down=0,0
        local distribution={0,0,0,0,0}
        for _,p in ipairs(catalog:getTargetPhotos()) do
            local a=assessment.read(p)
            local rating=valid(a)
            if not rating or p:getRawMetadata('isVideo')==true then missing=missing+1
            elseif a.aiAssessmentBatch~=(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch') or '') then stale=stale+1
            else
                local old=p:getRawMetadata('rating') or 0
                if old==rating then unchanged=unchanged+1
                else
                    assert(type(old)=='number' and old>=0 and old<=5,'Invalid native rating')
                    plan[#plan+1]={photo=p,old=old,new=rating,a=a,uuid=p:getRawMetadata('uuid')}
                    distribution[rating]=distribution[rating]+1
                    if rating>old then up=up+1 else down=down+1 end
                end
            end
        end
        local summary=#plan..' ratings to replace ('..up..' increased; '..down..' decreased).\n'..
            unchanged..' already match; '..missing..' missing/invalid assessments or videos skipped; '..stale..' outdated batch assessments skipped.'
        if #plan==0 then Dialogs.message('Apply AI Ratings',summary,'info'); return end
        local root=prefs.batchRoot
        if type(root)~='string' or Files.exists(root)~='directory' then
            local chosen=Dialogs.runOpenPanel{title='Choose location for rating audit',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
            if not chosen then return end
            root=chosen[1]
        end
        summary=summary..'\nNew ratings (1–5): '..table.concat(distribution,', ')..
            '\nDevelop changes since assessment cannot yet be detected. Confirm these ratings are still appropriate.'
        if Dialogs.confirm('Replace native Lightroom star ratings?',summary,'Apply','Cancel')~='ok' then return end
        local path=Paths.child(root,'AIRatingAudit-'..os.date('%Y%m%d-%H%M%S')..'-'..UUID.generateUUID()..'.csv')
        local f=assert(io.open(path,'wb'))
        row(f,{'PhotoID','PhotoUUID','PreviousRating','NewRating','AssessmentBatch','Rubric'})
        for _,e in ipairs(plan) do row(f,{e.photo.localIdentifier,e.uuid,e.old,e.new,e.a.aiAssessmentBatch,e.a.aiRubric}) end
        assert(f:close())
        local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
        local targets={}
        for _,e in ipairs(plan) do targets[#targets+1]=e.photo end
        local journal=recovery.prepare(root,targets,'Apply AI Ratings')
        local ran=false
        local result=catalog:withWriteAccessDo('Apply AI Ratings',function()
            recovery.verifyBefore(journal)
            for _,e in ipairs(plan) do
                assert(e.photo:getRawMetadata('uuid')==e.uuid and (e.photo:getRawMetadata('rating') or 0)==e.old,'Photo or native rating changed after confirmation')
                assert(assessment.same(assessment.read(e.photo),e.a),'Assessment changed after confirmation')
                assert(e.photo:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==e.a.aiAssessmentBatch,'Classification changed after confirmation')
            end
            for _,e in ipairs(plan) do e.photo:setRawMetadata('rating',e.new) end
            ran=true
        end)
        assert(ran and (result=='executed' or result==nil),'Rating write did not execute')
        for _,e in ipairs(plan) do assert(e.photo:getRawMetadata('rating')==e.new,'Rating verification failed; inspect audit before retrying') end
        local marker=assert(io.open(path..'.applied','wb'))
        assert(marker:write('Verified '..#plan..' ratings\n')); assert(marker:close())
        recovery.finish(journal)
    end)
    if not ok then Dialogs.message('Apply AI Ratings failed',tostring(err),'critical') end
end)
