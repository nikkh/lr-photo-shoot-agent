# Keyword restructuring (0.10.0.68)
Administration offers Preview hierarchy restructuring and Apply hierarchy restructuring. Select an ordered UTF-8 CSV with header Operation,SourcePath,Value. Paths use | separators and exact case. Each row uses the hierarchy after previous rows.
 
| Operation | SourcePath | Value |
|---|---|---|
| CREATE | full new organisational path | false |
| RENAME | existing full path | new leaf name |
| MOVE | existing full path | existing destination parent path |
| EXPORT | existing full path | true or false |
| MERGE | existing leaf path | existing destination path |

Preview simulates the plan without writes. Apply revalidates, prompts for backup and confirmation, then executes each operation in a separate catalogue write gate and verifies after commit. It compares full keyword paths, existing identities, synonyms, available export attributes and direct photo assignment sets. Person keywords and protected branches cannot be moved or renamed via their ancestors. MERGE is additive only: manually delete the old definition after checking that the destination contains the intended photographs. No definition is deleted by this tool. Case-only rename uses ignoreCase=false and fails if readback differs. MOVE requires Lightroom Classic SDK 13 or newer. Smart Collection rules, stored review paths and classifier path policies are not automatically migrated. Do not run concurrent catalogue edits. If apply fails, inspect catalogue and use current backup before retrying; atomic rollback is not promised.
 
Example (adapt paths to actual catalogue):
```csv
Operation,SourcePath,Value
RENAME,~WHAT|Objects,~Objects
CREATE,~WHAT|~Objects|~Domestic Objects,false
MOVE,~WHAT|~Objects|clock,~WHAT|~Objects|~Domestic Objects
EXPORT,~WHAT|~Objects,false
```

The unsupported Delete unused keyword definitions administration entry is removed; preview remains available. Use Lightroom's native interface for deletion.
 
Runtime acceptance: first use a small plan on a backed-up catalogue; verify preview does not mutate, invalid paths and collisions fail, protected descendants fail, case-only renames read back, move retains identity, merge adds destination without removing source, and export flags persist. Re-export hierarchy before proceeding with a large plan.
