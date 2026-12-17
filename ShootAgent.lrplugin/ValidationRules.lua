local prefix='sdktext:com.nikkh.lr-photo-shoot-agent.'
local function rule(criteria,operation,value) return {criteria=criteria,operation=operation,value=value} end
local function desc(...) local t={...}; t.combine='intersect'; return t end
local open=rule(prefix..'reviewStatus','all','Review required')
local complete=rule(prefix..'reviewStatus','all','Complete')
local defs={
    Workflow={
        {'01 - Awaiting Assessment',desc(rule('pick','==',0))},
        {'02 - Awaiting Development',desc(rule('pick','==',1),rule('labelColor','==','none'))},
        {'03 - Awaiting Classification',desc(rule('labelColor','==',2),rule('pick','!=',-1),rule('fileFormat','!=','VIDEO'))},
        {'04 - Ready for Use',desc(rule('pick','==',1),rule('labelColor','==',3),complete)},
        {'05 - Rejected',desc(rule('pick','==',-1),rule('labelColor','!=',1))},
        {'06 - To Delete',desc(rule('pick','==',-1),rule('labelColor','==',1))},
        {'07 - Classified - Review Required',desc(rule('labelColor','==',3),open)},
    },
    Review={
        {'Outstanding Issues',desc(open)},
        {'Proposed Keywords',desc(open,rule(prefix..'proposedKeywords','notEmpty',''))},
        {'Metadata Conflicts',desc(open,rule(prefix..'reviewCategories','all','Metadata conflict'))},
        {'Identification Required',desc(open,{combine='union',rule(prefix..'reviewCategories','all','Species'),rule(prefix..'reviewCategories','all','Subject identification')})},
    },
    Health={
        {'Missing Genre',desc(rule('keywords','noneOf','GENRE'))},
        {'Awaiting AI Enrichment',desc({combine='union',rule(prefix..'aiEnrichmentVersion','empty',''),rule(prefix..'aiEnrichmentVersion','noneOf','enrichment-1')},rule('fileFormat','!=','VIDEO'),rule('pick','!=',-1))},
        {'Missing Subject',desc(rule('keywords','noneOf','~WHAT'))},
        {'Missing Location',desc(rule('keywords','noneOf','~WHERE'))},
        {'Without Keywords',desc(rule('keywords','empty',''))},
    },
    ['AI Ratings']={}
}
local ai=defs['AI Ratings']
for i=5,1,-1 do ai[#ai+1]={i..(i==1 and ' star' or ' stars'),desc(rule(prefix..'aiRating','all',tostring(i)),rule('fileFormat','!=','VIDEO'))} end
ai[#ai+1]={'Four stars and above',desc({combine='union',rule(prefix..'aiRating','all','4'),rule(prefix..'aiRating','all','5')},rule('fileFormat','!=','VIDEO'))}
ai[#ai+1]={'Not assessed',desc(rule(prefix..'aiRating','empty',''),rule('fileFormat','!=','VIDEO'),rule('pick','!=',-1))}
-- Reference snapshot of consolidation defaults, overlaid with active quality rules.
local function loadModule(name) return dofile(import('LrPathUtils').child(_PLUGIN.path,name..'.lua')) end
local current=loadModule('QualityCollectionsV13').build(loadModule('QualityCollectionsV12'))
local intent=loadModule('IntentCollectionRules')
local paths=loadModule('CollectionLayout').groups
local expected={}
local function add(path,list)
    for _,d in ipairs(list) do
        if d[1]~='Not assessed' then expected[path..' / '..d[1]]=d[2] end
    end
end
for k,list in pairs(defs) do add('Photo Shoot Agent / '..paths[k],list) end
add('Photo Shoot Agent / '..paths.Health,current.health)
add('Photo Shoot Agent / '..paths['AI Ratings'],current.ratings)
for _,d in ipairs(intent.definitions) do add('Photographic Library',{{d[1],intent.rules(d[2])}}) end
return expected
