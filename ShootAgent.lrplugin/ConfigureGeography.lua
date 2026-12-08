local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local prefs=import 'LrPrefs'.prefsForPlugin()
local Files=import 'LrFileUtils'
Tasks.startAsyncTask(function()
    local ok,err=Tasks.pcall(function()
        local answer=Dialogs.confirm('Offline geographic lookup','Select an extracted GeoNames country or worldwide TSV file. Download free data from https://download.geonames.org/export/dump/ and extract the ZIP first. No network requests are made by the plugin. Cancel retains existing configuration.','Select file','Cancel','Disable lookup')
        if answer=='other' then prefs.geoNamesFile=nil; return end
        if answer~='ok' then return end
        local selected=Dialogs.runOpenPanel{title='Select extracted GeoNames text file',canChooseFiles=true,canChooseDirectories=false,allowsMultipleSelection=false,fileTypes={'txt','tsv'}}
        if not selected then return end
        local path=selected[1]
        assert(Files.exists(path)=='file','File missing')
        local f=assert(io.open(path,'rb'))
        local line=f:read('*l') or ''
        f:close()
        local _,tabs=line:gsub('\t','')
        assert(tabs==18,'Expected GeoNames 19-column tab-separated data')
        prefs.geoNamesFile=path
        Dialogs.message('Offline geography configured','Local geographic candidates will be included in future batch exports.','info')
    end)
    if not ok then Dialogs.message('Geography configuration failed',tostring(err),'critical') end
end)
