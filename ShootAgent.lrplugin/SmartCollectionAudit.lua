local Tasks=import 'LrTasks'
local App=import 'LrApplication'
local Dialogs=import 'LrDialogs'
local Paths=import 'LrPathUtils'
local Files=import 'LrFileUtils'
local Shell=import 'LrShell'
local Context=import 'LrFunctionContext'
local Progress=import 'LrProgressScope'
local UUID=import 'LrUUID'

-- Preserve numeric rule indexes, nested groups and named properties verbatim.
local function serialize(v,depth)
    local kind=type(v)
    if kind=='string' then return string.format('%q',v) end
    if kind=='number' or kind=='boolean' or kind=='nil' then return tostring(v) end
    assert(kind=='table' and depth<40,'Unsupported search description value')
    local keys={}
    for k in pairs(v) do
        assert(type(k)=='string' or type(k)=='number','Unsupported search description key')
        keys[#keys+1]=k
    end
    table.sort(keys,function(a,b)
        if type(a)==type(b) then return a<b end
        return type(a)<type(b)
    end)
    local out={}
    for _,k in ipairs(keys) do
        out[#out+1]='['..serialize(k,depth+1)..']='..serialize(v[k],depth+1)
    end
    return '{'..table.concat(out,', ')..'}'
end
local function row(f,values)
    local out={}
    for i,v in ipairs(values) do out[i]='"'..tostring(v):gsub('"','""')..'"' end
    assert(f:write(table.concat(out,',')..'\r\n'))
end
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        Context.callWithContext('Smart Collection audit',function(context)
            local chosen=Dialogs.runOpenPanel{title='Choose Smart Collection audit destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
            if not chosen then return end
            local progress=Progress{title='Audit collections',functionContext=context}
            progress:setCancelable(true)
            local function check()
                assert(not progress:isCanceled(),'Audit cancelled')
            end
            local catalog=App.activeCatalog()
            local rows={}
            local smart,regular,sets,errors=0,0,0,0
            local function walk(parent,path)
                for _,c in ipairs(parent:getChildCollections()) do
                    check()
                    local name=c:getName()
                    local isSmart=c:isSmartCollection()
                    local count,match,rules,problem='','','',''
                    local success,value=Tasks.pcall(function() return #c:getPhotos() end)
                    if success then count=value else problem='Count: '..tostring(value) end
                    if isSmart then
                        smart=smart+1
                        local success,value=Tasks.pcall(function()
                            local d=c:getSearchDescription()
                            return {match=tostring(d.combine or ''),rules=serialize(d,0)}
                        end)
                        if success then match=value.match; rules=value.rules
                        else problem=problem..' Rules: '..tostring(value) end
                    else regular=regular+1 end
                    if problem~='' then errors=errors+1 end
                    rows[#rows+1]={tostring(c.localIdentifier),path,name,isSmart and 'Smart' or 'Regular',count,match,rules,problem}
                    Tasks.yield()
                end
                for _,s in ipairs(parent:getChildCollectionSets()) do
                    check()
                    local name=s:getName()
                    sets=sets+1
                    rows[#rows+1]={tostring(s.localIdentifier),path,name,'Set','','','',''}
                    walk(s,path=='' and name or path..' / '..name)
                end
            end
            walk(catalog,'')
            check()
            local file=Paths.child(chosen[1],'SmartCollectionAudit-'..os.date('%Y%m%d-%H%M%S')..'-'..UUID.generateUUID():sub(1,8)..'.csv')
            local f=assert(io.open(file,'wb'))
            context:addCleanupHandler(function() f:close() end)
            row(f,{'CollectionID','ParentPath','Name','Type','PhotoCount','Match','SearchDescription','Error'})
            for _,r in ipairs(rows) do row(f,r) end
            assert(f:flush())
            progress:done()
            Shell.revealInShell(file)
            Dialogs.message('Smart Collection audit exported',smart..' smart collections; '..regular..' regular collections; '..sets..' sets; '..errors..' entries with errors.\nNo catalogue changes.\n'..file,'info')
        end)
    end)
    if not ok then Dialogs.message('Smart Collection audit failed',tostring(err),'critical') end
end)
