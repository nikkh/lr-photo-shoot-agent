# Photo Shoot Agent 1.4.0

Back up the catalogue, extract into a separate folder and retain the previous installation. Disable the old copy in Lightroom Classic Plug-in Manager and add the extracted ShootAgent.lrplugin. The metadata schema is unchanged from 1.3.3.

Choose Library → Plug-in Extras → Export GPS and Review Workload… and select a private folder. No selection, refresh or maintenance is required. The command reads the whole catalogue and reveals two CSV files together. Avoid changes during the scan. It performs no catalogue writes or network lookups. The reports can contain sensitive locations, filenames, captions and review notes. Share only with intended recipients.

## GPS

Rows are ordered by missing photo count. The scope is picked green stills. The deepest unambiguous ~WHERE path is matched exactly. Records with no path or competing paths go into separate totals. Counts include both resolvable and unresolved photographs. The status is computed from current GPS and the saved reference for that path. Invalid GPS is a subset of the missing total and requires inspection.

ExistingGPSPhotos counts same-path observations among picked green stills with GPS that the plugin treats as existing. Provenance cannot be guaranteed. Plugin-marked approximate and manually adjusted positions are counted separately and excluded from evidence. The two median columns use the lower middle of each axis over distinct six-decimal coordinate pairs. MaxDistanceKm measures the furthest observation from that estimate. A median can fall away from any capture site, particularly across the date line or for broad areas. These are research leads only. Reference columns describe existing saved references. No coordinates are assigned.

## Review

Filter InQueueByRule to Yes for the active non-rejected review queue. Count unique PhotoID values for photograph totals. Closed issues are omitted. Other open issues remain visible for reconciliation. Legacy summaries stay together. Unreadable records are labelled and require inspection. CurrentKeywords covers directly assigned subject, attribute, genre and location paths. ProposedAssigned and IncorrectAssigned check direct assignment. Blank means unavailable or multiline.

Group IDs are local to this export. Counts are distinct photographs. Exact groups compare category, reason, proposal, removal and relevant assignment states. Legacy, inactive and proposal-free records remain separate. Similar groups use the same final keyword ignoring case and repeated whitespace, even across different branches. SharedActionGroup uses the existing shared keyword command's eligibility test and exact proposed path. It indicates technical eligibility only. Inspect individual evidence and any additional open issues before acting. The CSV is diagnostic and cannot apply changes.

## Verification

Run texlua tests/workload140.lua from this folder for simulated grouping, CSV, paired export and cancellation tests. Existing parent, validation and rc2 tests are included. Live Lightroom execution remains to be verified.
