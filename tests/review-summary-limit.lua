-- Run from repository root: lua tests/review-summary-limit.lua
local issues=dofile('ShootAgent.lrplugin/ReviewIssues.lua')
local function rec(key,category,reason,proposed)
    return issues.legacy(key,category,reason,proposed,'test-batch')
end
local function check(records)
    local before=issues.pack(records)
    local s=issues.summary(records)
    for _,field in ipairs({'reviewStatus','reviewCategories','reviewReasons','proposedKeywords'}) do
        assert(#s[field]<512,field)
    end
    assert(issues.pack(records)==before,'Summary changed ledger')
    assert(issues.pack(issues.unpack(before))==before,'Ledger round trip changed data')
    return s
end
local a={rec('a','Species identification',string.rep('a',195),''),
         rec('b','Species identification',string.rep('b',196),''),
         rec('c','Species identification',string.rep('c',191),'~WHAT|Fungi|Shaggy Parasol')}
assert(195+196+191+2==584)
local s=check(a)
assert(s.open==3 and s.reviewStatus=='Review required')
assert(s.reviewReasons:find('[More in Resolve Review Issues]',1,true))
assert(s.proposedKeywords=='~WHAT|Fungi|Shaggy Parasol')
for _,n in ipairs({510,511,512,513}) do
    local r=check({rec('boundary','Species identification',string.rep('x',n),'')})
    if n<=511 then assert(#r.reviewReasons==n) else assert(r.reviewReasons:find('[More in Resolve Review Issues]',1,true)) end
end
-- Test every possible cut position through a four-byte UTF-8 code point.
for offset=0,3 do
    local r=check({rec('utf8','Species identification',string.rep('x',offset)..string.rep('\240\159\140\191',200),'')})
    local prefix=assert(r.reviewReasons:match('^(.*)\n%[More in Resolve Review Issues%]$'))
    assert((#prefix-offset)%4==0,'UTF-8 character split')
end
local many={}
for i=1,20 do
    many[i]=rec('issue'..i,string.rep('z',60)..i,string.rep('r',80),'~WHAT|Fungi|'..string.rep('k',40)..i)
end
many[21]=rec('conflict','Metadata conflict','Conflict','')
many[22]=rec('species','Species identification','Species','')
many[23]=rec('subject','Subject identification','Subject','')
many[24]=rec('declined','Other','Previously declined','~WHAT|Declined')
many[24].status='Declined'
local t=check(many)
assert(t.open==23 and t.proposedKeywords~='')
for _,token in ipairs({'Metadata conflict','Species','Subject identification'}) do
    assert(t.reviewCategories:find(token,1,true),'Missing collection token '..token)
end
assert(not t.proposedKeywords:find('Declined',1,true))
local props={}
_PLUGIN={}
local photo={setPropertyForPlugin=function(self,plugin,key,value)
    if key~='reviewIssueLedger' then assert(#value<512,key) end
    props[key]=value
end}
issues.write(photo,many)
assert(props.reviewIssueLedger==issues.pack(many))
assert(props.reviewReasons==t.reviewReasons)
issues.resolveAll(many,'Resolved','2026-12-08')
local done=check(many)
assert(done.open==0 and done.reviewStatus=='Complete')
assert(done.reviewCategories=='' and done.reviewReasons=='' and done.proposedKeywords=='')
assert(many[24].status=='Declined')
print('Review summary regression tests passed')
