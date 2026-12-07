local M={}
local Tasks=import 'LrTasks'
local Dialogs=import 'LrDialogs'
local prefs=import 'LrPrefs'.prefsForPlugin()
local UUID=import 'LrUUID'
-- A persistent guard fails closed across task contexts. Normal completion,
-- cancellation and caught errors release it. An interrupted process leaves
-- a lock that must be reviewed before explicit administrative reset.
function M.run(label,fn)
    if (prefs.migrationLock or '')~='' then
        Dialogs.message(label,'A migration or recovery operation is already running, or was interrupted. Do not start another operation until its outcome has been checked.','warning')
        return
    end
    local token=UUID.generateUUID()
    prefs.migrationLock=token
    prefs.migrationLabel=label
    local ok,err=Tasks.pcall(fn)
    if prefs.migrationLock==token then
        prefs.migrationLock=''
        prefs.migrationLabel=''
    end
    if not ok then error(err) end
end
return M
