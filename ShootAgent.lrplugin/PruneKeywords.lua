local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Shell=import 'LrShell'
local UUID=import 'LrUUID'
local roots={['~WHAT']=true,['~ATTRIBUTE']=true,['~CONTEXT']=true,['~PHOTOGRAPHY']=true}
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
local M={}
local guard=dofile(Paths.child(_PLUGIN.path,'MigrationGuard.lua'))
local layout=dofile(Paths.child(_PLUGIN.path,'CollectionLayout.lua'))
local function scan(catalog,allowYield)

        local used,refs={},{}
        for i,p in ipairs(catalog:getAllPhotos()) do
            for _,k in ipairs(p:getRawMetadata('keywords') or {}) do
                while k do used[k.localIdentifier]=true; k=k:getParent() end
            end
            if allowYield and i%100==0 then Tasks.yield() end
        end
        local function strings(v)
            if type(v)=='table' then for _,x in pairs(v) do strings(x) end
            elseif type(v)=='string' then refs[#refs+1]=v:lower() end
        end
        local function collections(parent)
            for _,c in ipairs(parent:getChildCollections()) do
                if c:isSmartCollection() then strings(c:getSearchDescription()) end
            end
            for _,s in ipairs(parent:getChildCollectionSets()) do collections(s) end
        end
        collections(catalog)
        local spec=dofile(Paths.child(_PLUGIN.path,'KeywordSpec.lua'))
        strings(spec)
        local candidates={}
        local function walk(k,parent)
            local name=k:getName()
            local path=parent and parent..'|'..name or name
            if name:lower()=='~who' or name:lower()=='~pets' or name:lower()=='~relationship' or name:lower()=='~project' or name:lower()=='~occasion' or k:getAttributes().keywordType=='person' then return false end
            local safe=parent~=nil and not used[k.localIdentifier] and name:sub(1,1)~='~'
            for _,ref in ipairs(refs) do
                if ref:find(name:lower(),1,true) then safe=false end
            end
            for _,alias in ipairs(k:getSynonyms() or {}) do
                for _,ref in ipairs(refs) do if ref:find(alias:lower(),1,true) then safe=false end end
            end
            for _,child in ipairs(k:getChildren()) do if not walk(child,path) then safe=false end end
            if safe then candidates[#candidates+1]={path=path,id=k.localIdentifier,keyword=k,synonyms=table.concat(k:getSynonyms() or {},'|'),export=tostring(k:getAttributes().includeOnExport)} end
            return safe
        end
        for _,k in ipairs(catalog:getKeywords()) do if roots[k:getName()] then walk(k,nil) end end
        return candidates
end
function M.run(apply)
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        guard.run('Unused keyword maintenance',function()
        local catalog=App.activeCatalog()
        local candidates=scan(catalog,true)
        local dest=Dialogs.runOpenPanel{title='Choose unused keyword audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not dest then return end
        local path=Paths.child(dest[1],'UnusedKeywords-'..UUID.generateUUID()..'.csv')
        local f=assert(io.open(path,'wb'))
        row(f,{'KeywordPath','KeywordID','Status','Synonyms','IncludeOnExport'})
        for _,r in ipairs(candidates) do row(f,{r.path,r.id,'Candidate only — review required',r.synonyms,r.export}) end
        assert(f:close())
        Shell.revealInShell(path)
        if not apply or #candidates==0 then
            Dialogs.message('Unused keyword preview',#candidates..' candidate definitions. No catalogue changes made.','info')
            return
        end
        if Dialogs.confirm('Delete unused keyword definitions?',#candidates..' candidates listed in the CSV opened in Finder. Review the list and ensure you have a current catalogue backup. Deletion is permanent; the CSV is an audit, not a complete backup. No assigned keywords or protected branches will be removed.','Delete unused keywords','Cancel')~='ok' then return end
        local function signature(records)
            local values={}
            for _,r in ipairs(records) do
                values[#values+1]=tostring(r.id)..'|'..r.path..'|'..r.synonyms..'|'..r.export
            end
            table.sort(values)
            return table.concat(values,'\n')
        end
        layout.gate(catalog,'Delete verified unused keyword definitions',function()
            local live=scan(catalog,false)
            assert(signature(live)==signature(candidates),'Catalogue or candidate list changed; run preview again')
            for _,r in ipairs(live) do assert(type(r.keyword.delete)=='function','Keyword deletion not supported by SDK') end
            for _,r in ipairs(live) do r.keyword:delete() end
        end)
        local remaining={}
        local function walk(k)
            remaining[tostring(k.localIdentifier)]=true
            for _,c in ipairs(k:getChildren()) do walk(c) end
        end
        for _,k in ipairs(catalog:getKeywords()) do walk(k) end
        for _,r in ipairs(candidates) do assert(not remaining[tostring(r.id)],'Post-delete verification failed: '..r.path) end
        local marker=assert(io.open(path..'.applied','wb'))
        assert(marker:write(tostring(#candidates)..' keyword definitions removed and verified\n'))
        assert(marker:close())
        Dialogs.message('Unused keywords removed',#candidates..' definitions removed. Audit: '..path,'info')
        end)
    end)
    if not ok then Dialogs.message('Unused keyword preview failed',tostring(err),'critical') end
end)
end
return M
