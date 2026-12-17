# Photo Shoot Agent 1.3.2

Back up the catalogue. Unzip into a separate folder, disable the previous copy and add ShootAgent.lrplugin in Plug-in Manager. Allow the private metadata upgrade to schema 11. Test first on a catalogue copy. The metadata upgrade stores per-photo exceptions. It does not clean up any assignments by itself.

## Review parent keywords

1. Select a picked, green-labelled photo with both car and sports car directly assigned. Run Refresh Selected Photo Quality to populate the new details on older photos. Under Metadata → Photo Shoot Agent → Direct Parent Assignments, check the full parent path and the indented descendants.
2. Open Library → Plug-in Extras → Review Parent Keywords. Choose Selection. The existing Administration command opens the same review.
3. Choose a path and an action. Preview writes a private CSV to your chosen folder. Check it before approving. Cancel leaves the CSV and makes no assignment changes.
4. If car describes an additional unidentified car, choose Keep these combinations. Reopen kept combinations reverses that choice. Exceptions apply only to the exact photo, parent and set of descriptive descendant paths and keyword identities. Changed combinations are assessed again.
5. To remove duplicates choose Remove redundant assignments. Only reviewed direct assignments are removed. Keyword definitions remain. Verify the specific keyword is still assigned and the quality flag has refreshed. Test Administration → Recovery → Restore Previous Metadata with the resulting journal. Keep the journal, .after and .applied files together.
6. For bulk review choose Entire catalogue and All descriptive parent paths. Only picked green stills qualify. Multiple levels may be removed in one operation. A → B → C retains C if A and B are both approved for removal. Check the CSV for separate subjects first. Keep exceptions on a smaller selection before rerunning bulk review.

## Organisational assignments

Review Parent Keywords counts protected roots, organisational parents with no directly assigned descriptive descendant, and candidates for Catalogue Maintenance. These are assignment counts. No organisational keywords are removed by this review. Run Administration → Quality — Audit entire catalogue subject keywords for individual photo IDs, paths, descendants and the Reason column. Review the protected root and unresolved cases manually. Catalogue Maintenance handles eligible organisational corrections separately with approval.

## Import and refresh

Import omits new broader subject assignments when a more specific descriptive keyword will be directly present, including dynamic additions. Existing assignments and explicit correction targets are preserved. Check the skipped count before applying. Imports, parent changes, restored metadata, approved suggestions and genre-based intent changes refresh affected quality indicators. After manual Lightroom keyword edits use Refresh Selected Photo Quality.

## Verification

From repository root run texlua tests/parents132.lua, texlua tests/rc2/test.lua and texlua tests/rc2/maintenance-test.lua. Tests cover policy and simulated operations. Live Lightroom installation, export/import, review UI and recovery need local verification.
