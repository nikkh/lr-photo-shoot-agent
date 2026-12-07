local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local prefs=import 'LrPrefs'.prefsForPlugin()
local M={}
local setName='Shoot Classification Batches'
local function gate(catalog,title,fn)
    local ran=false
    local result=catalog:withWriteAccessDo(title,function() fn(); ran=true end)
    assert(ran and (result=='executed' or result==nil),'Collection write did not execute')
end
local function findSet(catalog)
    local found
    for _,s in ipairs(catalog:getChildCollectionSets()) do
        if s:getName()==setName then assert(not found,'Duplicate batch collection set'); found=s end
    end
    return found
end
-- Recover dates only from completed original batch folders with matching full UUID.
function M.timestamp(dir,batch)
    if not dir then return nil end
    local stamp,short=Paths.leafName(dir):match('^ShootBatch%-(%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d)%-(%x%x%x%x%x%x%x%x)
    local parent=findSet(catalog)
    if not parent then
        gate(catalog,'Create Shoot Agent batch collection set',function()
            if not findSet(catalog) then assert(catalog:createCollectionSet(setName,nil,false)) end
        end)
        parent=assert(findSet(catalog),'Collection set missing after creation')
    end
    local count=0
    for batch,photos in pairs(groups) do
        assert(batch:match('^[%x%-]+$') and #batch==36,'Invalid batch UUID')
        local oldName='ShootBatch-'..batch
        local short=batch:sub(1,8)
        local stamp=dates[batch]
        local name=stamp and ('ShootBatch-'..stamp..'-'..short) or oldName
        local function find()
            local found
            for _,c in ipairs(parent:getChildCollections()) do
                local n=c:getName()
                local suffix=n:match('^ShootBatch%-%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d%-(%x%x%x%x%x%x%x%x)
            end
            return found
        end
        local collection=find()
        if not collection then
            gate(catalog,'Create Shoot Agent batch collection',function()
                if not find() then assert(catalog:createCollection(name,parent,false)) end
            end)
            collection=assert(find(),'Batch collection missing after creation')
        end
        assert(not collection:isSmartCollection(),'Batch collection name conflicts with Smart Collection')
        if stamp and collection:getName()~=name then
            gate(catalog,'Rename Shoot Agent batch collection',function()
                assert(collection:setName(name),'Cannot rename batch collection: '..name)
            end)
            assert(collection:getName()==name,'Batch collection rename not verified')
        end
        local function missing()
            local seen,add={},{}
            for _,p in ipairs(collection:getPhotos()) do seen[p.localIdentifier]=true end
            for _,p in ipairs(photos) do
                assert(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Photo batch identity changed')
                if not seen[p.localIdentifier] then add[#add+1]=p end
            end
            return add
        end
        if #missing()>0 then
            gate(catalog,'Populate Shoot Agent batch collection',function()
                local add=missing()
                if #add>0 then collection:addPhotos(add) end
            end)
        end
        assert(#missing()==0,'Batch collection membership verification failed')
        count=count+1
    end
    return count
end
function M.rebuild()
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            local groups,n,photos={},0,0
            for i,p in ipairs(catalog:getAllPhotos()) do
                local batch=p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')
                if batch and batch~='' then
                    if not groups[batch] then groups[batch]={}; n=n+1 end
                    table.insert(groups[batch],p); photos=photos+1
                end
                if i%100==0 then Tasks.yield() end
            end
            if n==0 then Dialogs.message(label,'No classified batches found.','info'); return end
            local root=Dialogs.runOpenPanel{title='Choose folder containing original batch folders (for chronological names)',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false,initialDirectory=prefs.batchRoot}
            if not root then return end
            local dates={}
            for dir in Files.directoryEntries(root[1]) do
                if Files.exists(dir)=='directory' then
                    local f=io.open(Paths.child(dir,'manifest.csv'),'rb')
                    if f then
                        local contents=f:read(65536) or ''; f:close()
                        local batch=contents:match('"BatchID","([%x%-]+)"')
                        if batch and groups[batch] then
                            local stamp=M.timestamp(dir,batch)
                            if stamp then
                                assert(not dates[batch] or dates[batch]==stamp,'Conflicting export timestamps for '..batch)
                                dates[batch]=stamp
                            end
                        end
                    end
                end
            end
            local dated=0
            for _ in pairs(dates) do dated=dated+1 end
            if Dialogs.confirm(label..' — restore batch collections?',
                n..' batches; '..photos..' photographs. '..dated..' export timestamps recovered. Rename matching collections, create missing collections and add missing members. No photo metadata changes.',
                'Restore','Cancel')~='ok' then return end
            local count=M.ensure(catalog,groups,dates)
            Dialogs.message(label..' — collections verified',count..' batch collections.','info')
        end)
        if not ok then Dialogs.message(label..' — batch collection operation failed',tostring(err),'critical') end
    end)
end
return M
)
    if not stamp or short:lower()~=batch:sub(1,8):lower() then return nil end
    if Files.exists(Paths.child(dir,'COMPLETE.txt'))~='file' then return nil end
    local f=io.open(Paths.child(dir,'manifest.csv'),'rb')
    if not f then return nil end
    local contents=f:read(65536) or ''; f:close()
    local id=contents:match('"BatchID","([%x%-]+)"')
    if id~=batch then return nil end
    return stamp
end
function M.ensure(catalog,groups,dates)
    dates=dates or {}
    local parent=findSet(catalog)
    if not parent then
        gate(catalog,'Create Shoot Agent batch collection set',function()
            if not findSet(catalog) then assert(catalog:createCollectionSet(setName,nil,false)) end
        end)
        parent=assert(findSet(catalog),'Collection set missing after creation')
    end
    local count=0
    for batch,photos in pairs(groups) do
        assert(batch:match('^[%x%-]+$') and #batch==36,'Invalid batch UUID')
        local name='ShootBatch-'..batch
        local function find()
            local found
            for _,c in ipairs(parent:getChildCollections()) do
                if c:getName()==name then assert(not found,'Duplicate batch collection'); found=c end
            end
            return found
        end
        local collection=find()
        if not collection then
            gate(catalog,'Create Shoot Agent batch collection',function()
                if not find() then assert(catalog:createCollection(name,parent,false)) end
            end)
            collection=assert(find(),'Batch collection missing after creation')
        end
        assert(not collection:isSmartCollection(),'Batch collection name conflicts with Smart Collection')
        local function missing()
            local seen,add={},{}
            for _,p in ipairs(collection:getPhotos()) do seen[p.localIdentifier]=true end
            for _,p in ipairs(photos) do
                assert(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Photo batch identity changed')
                if not seen[p.localIdentifier] then add[#add+1]=p end
            end
            return add
        end
        if #missing()>0 then
            gate(catalog,'Populate Shoot Agent batch collection',function()
                local add=missing()
                if #add>0 then collection:addPhotos(add) end
            end)
        end
        assert(#missing()==0,'Batch collection membership verification failed')
        count=count+1
    end
    return count
end
function M.rebuild()
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            local groups,n,photos={},0,0
            for i,p in ipairs(catalog:getAllPhotos()) do
                local batch=p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')
                if batch and batch~='' then
                    if not groups[batch] then groups[batch]={}; n=n+1 end
                    table.insert(groups[batch],p); photos=photos+1
                end
                if i%100==0 then Tasks.yield() end
            end
            if n==0 then Dialogs.message(label,'No classified batches found.','info'); return end
            if Dialogs.confirm(label..' — restore batch collections?',
                n..' batches; '..photos..' photographs. Create missing collections and add missing members only. No photo metadata changes.',
                'Restore','Cancel')~='ok' then return end
            local count=M.ensure(catalog,groups)
            Dialogs.message(label..' — collections verified',count..' batch collections.','info')
        end)
        if not ok then Dialogs.message(label..' — batch collection operation failed',tostring(err),'critical') end
    end)
end
return M
)
                if n==oldName or n==name or (suffix and suffix:lower()==short:lower()) then
                    assert(not c:isSmartCollection(),'Batch collection conflicts with Smart Collection')
                    for _,p in ipairs(c:getPhotos()) do
                        assert(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Batch collection identity conflict: '..n)
                    end
                    assert(not found,'Duplicate batch collection'); found=c
                end
            end
            return found
        end
        local collection=find()
        if not collection then
            gate(catalog,'Create Shoot Agent batch collection',function()
                if not find() then assert(catalog:createCollection(name,parent,false)) end
            end)
            collection=assert(find(),'Batch collection missing after creation')
        end
        assert(not collection:isSmartCollection(),'Batch collection name conflicts with Smart Collection')
        local function missing()
            local seen,add={},{}
            for _,p in ipairs(collection:getPhotos()) do seen[p.localIdentifier]=true end
            for _,p in ipairs(photos) do
                assert(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Photo batch identity changed')
                if not seen[p.localIdentifier] then add[#add+1]=p end
            end
            return add
        end
        if #missing()>0 then
            gate(catalog,'Populate Shoot Agent batch collection',function()
                local add=missing()
                if #add>0 then collection:addPhotos(add) end
            end)
        end
        assert(#missing()==0,'Batch collection membership verification failed')
        count=count+1
    end
    return count
end
function M.rebuild()
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            local groups,n,photos={},0,0
            for i,p in ipairs(catalog:getAllPhotos()) do
                local batch=p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')
                if batch and batch~='' then
                    if not groups[batch] then groups[batch]={}; n=n+1 end
                    table.insert(groups[batch],p); photos=photos+1
                end
                if i%100==0 then Tasks.yield() end
            end
            if n==0 then Dialogs.message(label,'No classified batches found.','info'); return end
            if Dialogs.confirm(label..' — restore batch collections?',
                n..' batches; '..photos..' photographs. Create missing collections and add missing members only. No photo metadata changes.',
                'Restore','Cancel')~='ok' then return end
            local count=M.ensure(catalog,groups)
            Dialogs.message(label..' — collections verified',count..' batch collections.','info')
        end)
        if not ok then Dialogs.message(label..' — batch collection operation failed',tostring(err),'critical') end
    end)
end
return M
)
    if not stamp or short:lower()~=batch:sub(1,8):lower() then return nil end
    if Files.exists(Paths.child(dir,'COMPLETE.txt'))~='file' then return nil end
    local f=io.open(Paths.child(dir,'manifest.csv'),'rb')
    if not f then return nil end
    local contents=f:read(65536) or ''; f:close()
    local id=contents:match('"BatchID","([%x%-]+)"')
    if id~=batch then return nil end
    return stamp
end
function M.ensure(catalog,groups,dates)
    dates=dates or {}
    local parent=findSet(catalog)
    if not parent then
        gate(catalog,'Create Shoot Agent batch collection set',function()
            if not findSet(catalog) then assert(catalog:createCollectionSet(setName,nil,false)) end
        end)
        parent=assert(findSet(catalog),'Collection set missing after creation')
    end
    local count=0
    for batch,photos in pairs(groups) do
        assert(batch:match('^[%x%-]+$') and #batch==36,'Invalid batch UUID')
        local name='ShootBatch-'..batch
        local function find()
            local found
            for _,c in ipairs(parent:getChildCollections()) do
                if c:getName()==name then assert(not found,'Duplicate batch collection'); found=c end
            end
            return found
        end
        local collection=find()
        if not collection then
            gate(catalog,'Create Shoot Agent batch collection',function()
                if not find() then assert(catalog:createCollection(name,parent,false)) end
            end)
            collection=assert(find(),'Batch collection missing after creation')
        end
        assert(not collection:isSmartCollection(),'Batch collection name conflicts with Smart Collection')
        local function missing()
            local seen,add={},{}
            for _,p in ipairs(collection:getPhotos()) do seen[p.localIdentifier]=true end
            for _,p in ipairs(photos) do
                assert(p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')==batch,'Photo batch identity changed')
                if not seen[p.localIdentifier] then add[#add+1]=p end
            end
            return add
        end
        if #missing()>0 then
            gate(catalog,'Populate Shoot Agent batch collection',function()
                local add=missing()
                if #add>0 then collection:addPhotos(add) end
            end)
        end
        assert(#missing()==0,'Batch collection membership verification failed')
        count=count+1
    end
    return count
end
function M.rebuild()
    Tasks.startAsyncTask(function()
        local label='Photo Shoot Agent (version unavailable)'
        local ok,err=Tasks.pcall(function()
            local v=dofile(Paths.child(_PLUGIN.path,'Info.lua')).VERSION
            label=string.format('Photo Shoot Agent %d.%d.%d.%d',v.major,v.minor,v.revision,v.build)
            local catalog=App.activeCatalog()
            local groups,n,photos={},0,0
            for i,p in ipairs(catalog:getAllPhotos()) do
                local batch=p:getPropertyForPlugin(_PLUGIN,'classifiedBatch')
                if batch and batch~='' then
                    if not groups[batch] then groups[batch]={}; n=n+1 end
                    table.insert(groups[batch],p); photos=photos+1
                end
                if i%100==0 then Tasks.yield() end
            end
            if n==0 then Dialogs.message(label,'No classified batches found.','info'); return end
            if Dialogs.confirm(label..' — restore batch collections?',
                n..' batches; '..photos..' photographs. Create missing collections and add missing members only. No photo metadata changes.',
                'Restore','Cancel')~='ok' then return end
            local count=M.ensure(catalog,groups)
            Dialogs.message(label..' — collections verified',count..' batch collections.','info')
        end)
        if not ok then Dialogs.message(label..' — batch collection operation failed',tostring(err),'critical') end
    end)
end
return M
