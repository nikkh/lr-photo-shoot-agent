# Photo Shoot Agent 1.4.2

## Private plan

The GitHub version contains the reusable code only. The private installation adds ShootAgent.lrplugin/PrivateGeoPlan.lua, a local Lua script containing the approved-for-preview list. Treat this script like any executable. Use only your own trusted copy. Keep the package, previews and recovery files private. GPS can travel with exported images. Check location removal when exporting for public use.

## First run

1. Back up the Lightroom Classic catalogue. Keep the previous installation and extract the private ZIP to a separate folder. Disable the previous copy and add ShootAgent.lrplugin in Plug-in Manager. No schema change is required.
2. Open Library → Plug-in Extras → Resolve Geographic Evidence… . The first four options cover whole action categories. Scroll further down to choose one named group. To limit a group to selected photos, select them in Lightroom before opening the command and tick the selection option.
3. Choose a private folder for the preview and recovery journal. Open the revealed CSV and check the proposed rows. Coordinates are latitude followed by longitude. Negative longitude is west. Skipped items will not be written. The CSV is a report. Editing it has no effect.
4. Cancel without changing catalogue records or apply the displayed count. Avoid concurrent edits. After a small test, check the map and GPS status. Repeat runs skip changes already made. Use Export Geographic Evidence… for an independent after snapshot.

## Action categories

- Fill writes approximate coordinates and private GPS provenance only when the GPS field is empty. A proposed location can represent a venue, viewpoint or neighbourhood. It is not a measured capture position.
- Move replaces one direct ~WHERE assignment. It may create missing descriptive location keywords. It fills GPS only where a coordinate is listed. Native city, state, country and sublocation fields stay unchanged.
- Repair replaces existing coordinates only if they still match the listed suspect value at six decimal places. Verify the replacement location for each group. Existing review flags stay open.
- Review resolves only the matching open issue if the proposed path or its descendant is now assigned and the old path is absent. Check the original reason first. A matching keyword alone cannot verify GPS or native fields. Other issues remain open.

Each action checks catalogue-local ID, filename, capture timestamp, classification batch, direct location paths, pick and green label, GPS and stored status. Changes since export may cause skips. No People, title, caption, star or intent edits are requested. No external geocoding service is called.

## Recovery

Each applied run creates a Recovery-*.journal and companion .after and .applied files in the preview folder. Keep all three together. In Administration… choose Recovery — Restore Previous Metadata and select the original .journal. Restore the newest run first. Changed records may be excluded. Restoring assignments leaves newly created keyword definitions in the catalogue. If interrupted before the companion files are complete, stop and inspect the catalogue backup before continuing.

## Tests

Run texlua tests/resolution142.lua from the release directory. The test uses simulated Lightroom records, including a menu and disk journal test. If a private plan is present each row is exercised against a simulated before state. This does not validate real-world coordinates or Lightroom SDK behaviour.
