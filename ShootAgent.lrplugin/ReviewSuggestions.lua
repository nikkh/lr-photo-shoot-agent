local Paths=import 'LrPathUtils'
local Dialogs=import 'LrDialogs'
local M={}
local location=dofile(Paths.child(_PLUGIN.path,'Location.lua'))
local issues=dofile(Paths.child(_PLUGIN.path,'ReviewIssues.lua'))
local recovery=dofile(Paths.child(_PLUGIN.path,'RecoveryJournal.lua'))
local policy=dofile(Paths.child(_PLUGIN.path,'EnrichmentPolicy.lua'))
local function allowed(path)
    local root=path:match('^([^|]+)|')
    if not ({['~WHAT']=true,['~ATTRIBUTE']=true,['~PHOTOGRAPHY']=true,['~CONTEXT']=true,['~WHERE']=true})[root] then return false end
    if #path>512 or path:find('[%c]') or path:find('||',1,true) or path:sub(-1)=='|' then return false end
    for part in path:gmatch('[^|]+') do
        local n=part:lower()
        if n=='~who' or n=='~pets' or n=='~relationship' or n=='~project' or n=='~occasion' or part~=part:match('^%s*(.-)%s*$') or #part>100 then return false end
    end
    return path:match('[^|]+$'):sub(1,1)~='~' and policy.assignable(path)
end
local function index(catalog)
    local out={}
    local function walk(k,parent)
        local name=k:getName()
        local n=name:lower()
        if n=='~who' or n=='~pets' or n=='~relationship' or n=='~project' or n=='~occasion' or k:getAttributes().keywordType=='person' then return end
        local path=parent and parent..'|'..name or name
        assert(not out[path],'Ambiguous keyword path')
        out[path]=k
        for _,c in ipairs(k:getChildren()) do walk(c,path) end
    end
    for _,k in ipairs(catalog:getKeywords()) do walk(k,nil) end
    return out
end
local function assigned(p,k)
    for _,v in ipairs(p:getRawMetadata('keywords') or {}) do if v.localIdentifier==k.localIdentifier then return true end end
    return false
end
local function unique(idx,leaf,root)
    local found
    for path in pairs(idx) do
        if allowed(path) and path:sub(1,#root+1)==root..'|' and path:match('[^|]+$'):lower()==leaf:lower() then
            if found then return nil end
            found=path
        end
    end
    return found
end
function M.suggest(catalog,p,r)
    if r.proposed~='' then return {proposed=r.proposed,incorrect=r.incorrect} end
    local idx=index(catalog)
    local a,b=r.reason:match('Existing locality keyword (.-) appears to be a misspelling of (.-);')
    local old,new
    if a then
        old=unique(idx,a,'~WHERE')
        if old and assigned(p,idx[old]) then new=unique(idx,b,'~WHERE') or old:match('^(.*)|')..'|'..b end
    else
        a,b=r.reason:match('Existing (.-) keyword conflicts with (.-) wording in filename')
        if a then old=unique(idx,a,'~WHERE'); new=unique(idx,b,'~WHERE')
        else
            a,b=r.reason:match('existing (.-) keyword should be replaced by a (.-) classification')
            if a then
                old=unique(idx,a,'~WHAT')
                if old then new=unique(idx,b,'~WHAT') or old:match('^(.*)|')..'|'..b end
                -- Former use may coexist with current structural description.
                old=nil
            else
                b=r.reason:match('resembles an? ([%a%- ]+),')
                if b then new=unique(idx,b,'~WHAT') end
            end
        end
    end
    -- Historical prose may name a specific former establishment, while the
    -- catalogue uses a generic former-use term. Never infer a removal here.
    if not new and r.category=='Metadata conflict' then
        local reason=r.reason:lower()
        local former=reason:match('former%s+([^.;]+)')
        if former then
            local matches={}
            for path in pairs(idx) do
                if allowed(path) and path:match('^~WHAT|') then
                    local leaf=path:match('[^|]+$'):lower()
                    local kind=leaf:match('^former (.+)$')
                    if kind and (former==kind or former:sub(-#kind-1)==' '..kind) then
                        matches[#matches+1]=path
                    end
                end
            end
            if #matches==1 then new=matches[1]; old=nil end
        end
    end
    if old and not assigned(p,idx[old]) then old=nil end
    return {proposed=new or '',incorrect=old or '',alreadyAssigned=new and idx[new] and assigned(p,idx[new]) or false}
end
function M.apply(catalog,p,original,records,chosen,proposal,incorrect,read,same,gate,label)
    assert(allowed(proposal),'Invalid or protected proposed path')
    local idx=index(catalog)
    local old=incorrect~='' and assert(idx[incorrect],'Incorrect keyword missing') or nil
    if old then
        assert(allowed(incorrect) and incorrect~=proposal and incorrect:match('^[^|]+')==proposal:match('^[^|]+') and assigned(p,old),'Invalid replacement')
    end
    local geo=proposal:match('^~WHERE|')~=nil
    local values,prior
    if geo then
        prior=location.read(p)
        local Views=import 'LrView'
        local Context=import 'LrFunctionContext'
        local Binding=import 'LrBinding'
        Context.callWithContext('Confirm native location',function(context)
            local props=Binding.makePropertyTable(context)
            for _,k in ipairs(location.fields) do props[k]=prior[k] end
            local f=Views.osFactory()
            local rows={bind_to_object=props,spacing=f:control_spacing(),f:static_text{title='Confirm capture location fields. Blank clears a field. GPS is not changed.'},f:static_text{title=proposal,width_in_chars=65}}
            for _,k in ipairs(location.fields) do
                rows[#rows+1]=f:static_text{title=k}
                rows[#rows+1]=f:edit_field{value=Views.bind(k),width_in_chars=55}
            end
            if Dialogs.presentModalDialog{title='Confirm geographic metadata',contents=f:column(rows),actionVerb='Continue'}=='ok' then
                values={}
                for _,k in ipairs(location.fields) do values[k]=props[k] or ''; assert(#values[k]<=160 and not values[k]:find('[%c]'),'Invalid location field') end
            end
        end)
        if not values then return end
    end
    local missing={}
    local q=proposal
    while not idx[q] do missing[#missing+1]=q; q=assert(q:match('^(.*)|[^|]+$'),'Managed root missing') end
    local summary='Assign: '..proposal..'\nRemove: '..(incorrect~='' and incorrect or '(none)')..'\nNew definitions: '..#missing
    if geo then for _,k in ipairs(location.fields) do summary=summary..'\n'..k..': '..prior[k]..' -> '..values[k] end end
    if Dialogs.confirm(label..' — confirm edited proposal?',summary,'Apply','Cancel')~='ok' then return end
    local Files=import 'LrFileUtils'
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local selected=Dialogs.runOpenPanel{title='Choose recovery destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not selected then return end
        root=selected[1]
    end
    local journal=recovery.prepare(root,{p},'Human review keyword and location correction')
    for i=#missing,1,-1 do
        local path=missing[i]
        gate(catalog,'Create approved keyword definition',function()
            recovery.verifyBefore(journal)
            local live=index(catalog)
            assert(not live[path],'Keyword appeared since confirmation')
            local parent,name=path:match('^(.*)|([^|]+)$')
            local k=assert(live[parent],'Missing parent')
            for _,child in ipairs(k:getChildren()) do
                assert(child:getName():lower()~=name:lower(),'Case conflict')
                for _,alias in ipairs(child:getSynonyms() or {}) do assert(alias:lower()~=name:lower(),'Synonym conflict') end
            end
            assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',k,false),'Keyword creation failed')
        end)
    end
    gate(catalog,'Apply human review correction',function()
        recovery.verifyBefore(journal)
        assert(same(read(p),original),'Review changed')
        local live=index(catalog)
        local target=assert(live[proposal],'Proposed keyword missing')
        if old then assert(live[incorrect] and live[incorrect].localIdentifier==old.localIdentifier and assigned(p,old),'Original assignment changed'); p:removeKeyword(old) end
        if not assigned(p,target) then p:addKeyword(target) end
        if geo then
            assert(location.same(location.read(p),prior),'Native location changed')
            for _,k in ipairs(location.fields) do if prior[k]~=values[k] then p:setRawMetadata(location.sdkKey(k),values[k]) end end
        end
        chosen.status='Resolved'
        chosen.decisionDate=os.date('%Y-%m-%d')
        chosen.resolutionEvidence=(chosen.resolutionEvidence or '')..'\nHuman approved: '..proposal..'; removed: '..incorrect
        issues.write(p,records)
    end)
    local live=index(catalog)
    assert(assigned(p,assert(live[proposal])) and (not old or not assigned(p,old)),'Assignment verification failed')
    if geo then assert(location.same(location.read(p),values),'Location verification failed') end
    assert(issues.read(p)==issues.pack(records),'Review verification failed')
    recovery.finish(journal)
end
return M
):lower()
                    local kind=leaf:match('^former (.+)
end
function M.apply(catalog,p,original,records,chosen,proposal,incorrect,read,same,gate,label)
    assert(allowed(proposal),'Invalid or protected proposed path')
    local idx=index(catalog)
    local old=incorrect~='' and assert(idx[incorrect],'Incorrect keyword missing') or nil
    if old then
        assert(allowed(incorrect) and incorrect~=proposal and incorrect:match('^[^|]+')==proposal:match('^[^|]+') and assigned(p,old),'Invalid replacement')
    end
    local geo=proposal:match('^~WHERE|')~=nil
    local values,prior
    if geo then
        prior=location.read(p)
        local Views=import 'LrView'
        local Context=import 'LrFunctionContext'
        local Binding=import 'LrBinding'
        Context.callWithContext('Confirm native location',function(context)
            local props=Binding.makePropertyTable(context)
            for _,k in ipairs(location.fields) do props[k]=prior[k] end
            local f=Views.osFactory()
            local rows={bind_to_object=props,spacing=f:control_spacing(),f:static_text{title='Confirm capture location fields. Blank clears a field. GPS is not changed.'},f:static_text{title=proposal,width_in_chars=65}}
            for _,k in ipairs(location.fields) do
                rows[#rows+1]=f:static_text{title=k}
                rows[#rows+1]=f:edit_field{value=Views.bind(k),width_in_chars=55}
            end
            if Dialogs.presentModalDialog{title='Confirm geographic metadata',contents=f:column(rows),actionVerb='Continue'}=='ok' then
                values={}
                for _,k in ipairs(location.fields) do values[k]=props[k] or ''; assert(#values[k]<=160 and not values[k]:find('[%c]'),'Invalid location field') end
            end
        end)
        if not values then return end
    end
    local missing={}
    local q=proposal
    while not idx[q] do missing[#missing+1]=q; q=assert(q:match('^(.*)|[^|]+$'),'Managed root missing') end
    local summary='Assign: '..proposal..'\nRemove: '..(incorrect~='' and incorrect or '(none)')..'\nNew definitions: '..#missing
    if geo then for _,k in ipairs(location.fields) do summary=summary..'\n'..k..': '..prior[k]..' -> '..values[k] end end
    if Dialogs.confirm(label..' — confirm edited proposal?',summary,'Apply','Cancel')~='ok' then return end
    local Files=import 'LrFileUtils'
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local selected=Dialogs.runOpenPanel{title='Choose recovery destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not selected then return end
        root=selected[1]
    end
    local journal=recovery.prepare(root,{p},'Human review keyword and location correction')
    for i=#missing,1,-1 do
        local path=missing[i]
        gate(catalog,'Create approved keyword definition',function()
            recovery.verifyBefore(journal)
            local live=index(catalog)
            assert(not live[path],'Keyword appeared since confirmation')
            local parent,name=path:match('^(.*)|([^|]+)$')
            local k=assert(live[parent],'Missing parent')
            for _,child in ipairs(k:getChildren()) do
                assert(child:getName():lower()~=name:lower(),'Case conflict')
                for _,alias in ipairs(child:getSynonyms() or {}) do assert(alias:lower()~=name:lower(),'Synonym conflict') end
            end
            assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',k,false),'Keyword creation failed')
        end)
    end
    gate(catalog,'Apply human review correction',function()
        recovery.verifyBefore(journal)
        assert(same(read(p),original),'Review changed')
        local live=index(catalog)
        local target=assert(live[proposal],'Proposed keyword missing')
        if old then assert(live[incorrect] and live[incorrect].localIdentifier==old.localIdentifier and assigned(p,old),'Original assignment changed'); p:removeKeyword(old) end
        if not assigned(p,target) then p:addKeyword(target) end
        if geo then
            assert(location.same(location.read(p),prior),'Native location changed')
            for _,k in ipairs(location.fields) do if prior[k]~=values[k] then p:setRawMetadata(location.sdkKey(k),values[k]) end end
        end
        chosen.status='Resolved'
        chosen.decisionDate=os.date('%Y-%m-%d')
        chosen.resolutionEvidence=(chosen.resolutionEvidence or '')..'\nHuman approved: '..proposal..'; removed: '..incorrect
        issues.write(p,records)
    end)
    local live=index(catalog)
    assert(assigned(p,assert(live[proposal])) and (not old or not assigned(p,old)),'Assignment verification failed')
    if geo then assert(location.same(location.read(p),values),'Location verification failed') end
    assert(issues.read(p)==issues.pack(records),'Review verification failed')
    recovery.finish(journal)
end
return M
)
                    if kind and (former==kind or former:sub(-#kind-1)==' '..kind) then
                        matches[#matches+1]=path
                    end
                end
            end
            if #matches==1 then new=matches[1]; old=nil end
        end
    end
    if old and not assigned(p,idx[old]) then old=nil end
    return {proposed=new or '',incorrect=old or '',alreadyAssigned=new and idx[new] and assigned(p,idx[new]) or false}
end
function M.apply(catalog,p,original,records,chosen,proposal,incorrect,read,same,gate,label)
    assert(allowed(proposal),'Invalid or protected proposed path')
    local idx=index(catalog)
    local old=incorrect~='' and assert(idx[incorrect],'Incorrect keyword missing') or nil
    if old then
        assert(allowed(incorrect) and incorrect~=proposal and incorrect:match('^[^|]+')==proposal:match('^[^|]+') and assigned(p,old),'Invalid replacement')
    end
    local geo=proposal:match('^~WHERE|')~=nil
    local values,prior
    if geo then
        prior=location.read(p)
        local Views=import 'LrView'
        local Context=import 'LrFunctionContext'
        local Binding=import 'LrBinding'
        Context.callWithContext('Confirm native location',function(context)
            local props=Binding.makePropertyTable(context)
            for _,k in ipairs(location.fields) do props[k]=prior[k] end
            local f=Views.osFactory()
            local rows={bind_to_object=props,spacing=f:control_spacing(),f:static_text{title='Confirm capture location fields. Blank clears a field. GPS is not changed.'},f:static_text{title=proposal,width_in_chars=65}}
            for _,k in ipairs(location.fields) do
                rows[#rows+1]=f:static_text{title=k}
                rows[#rows+1]=f:edit_field{value=Views.bind(k),width_in_chars=55}
            end
            if Dialogs.presentModalDialog{title='Confirm geographic metadata',contents=f:column(rows),actionVerb='Continue'}=='ok' then
                values={}
                for _,k in ipairs(location.fields) do values[k]=props[k] or ''; assert(#values[k]<=160 and not values[k]:find('[%c]'),'Invalid location field') end
            end
        end)
        if not values then return end
    end
    local missing={}
    local q=proposal
    while not idx[q] do missing[#missing+1]=q; q=assert(q:match('^(.*)|[^|]+$'),'Managed root missing') end
    local summary='Assign: '..proposal..'\nRemove: '..(incorrect~='' and incorrect or '(none)')..'\nNew definitions: '..#missing
    if geo then for _,k in ipairs(location.fields) do summary=summary..'\n'..k..': '..prior[k]..' -> '..values[k] end end
    if Dialogs.confirm(label..' — confirm edited proposal?',summary,'Apply','Cancel')~='ok' then return end
    local Files=import 'LrFileUtils'
    local prefs=import 'LrPrefs'.prefsForPlugin()
    local root=prefs.batchRoot
    if type(root)~='string' or Files.exists(root)~='directory' then
        local selected=Dialogs.runOpenPanel{title='Choose recovery destination',canChooseFiles=false,canChooseDirectories=true,allowsMultipleSelection=false}
        if not selected then return end
        root=selected[1]
    end
    local journal=recovery.prepare(root,{p},'Human review keyword and location correction')
    for i=#missing,1,-1 do
        local path=missing[i]
        gate(catalog,'Create approved keyword definition',function()
            recovery.verifyBefore(journal)
            local live=index(catalog)
            assert(not live[path],'Keyword appeared since confirmation')
            local parent,name=path:match('^(.*)|([^|]+)$')
            local k=assert(live[parent],'Missing parent')
            for _,child in ipairs(k:getChildren()) do
                assert(child:getName():lower()~=name:lower(),'Case conflict')
                for _,alias in ipairs(child:getSynonyms() or {}) do assert(alias:lower()~=name:lower(),'Synonym conflict') end
            end
            assert(catalog:createKeyword(name,{},name:sub(1,1)~='~',k,false),'Keyword creation failed')
        end)
    end
    gate(catalog,'Apply human review correction',function()
        recovery.verifyBefore(journal)
        assert(same(read(p),original),'Review changed')
        local live=index(catalog)
        local target=assert(live[proposal],'Proposed keyword missing')
        if old then assert(live[incorrect] and live[incorrect].localIdentifier==old.localIdentifier and assigned(p,old),'Original assignment changed'); p:removeKeyword(old) end
        if not assigned(p,target) then p:addKeyword(target) end
        if geo then
            assert(location.same(location.read(p),prior),'Native location changed')
            for _,k in ipairs(location.fields) do if prior[k]~=values[k] then p:setRawMetadata(location.sdkKey(k),values[k]) end end
        end
        chosen.status='Resolved'
        chosen.decisionDate=os.date('%Y-%m-%d')
        chosen.resolutionEvidence=(chosen.resolutionEvidence or '')..'\nHuman approved: '..proposal..'; removed: '..incorrect
        issues.write(p,records)
    end)
    local live=index(catalog)
    assert(assigned(p,assert(live[proposal])) and (not old or not assigned(p,old)),'Assignment verification failed')
    if geo then assert(location.same(location.read(p),values),'Location verification failed') end
    assert(issues.read(p)==issues.pack(records),'Review verification failed')
    recovery.finish(journal)
end
return M
