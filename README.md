# Lightroom Photo Shoot Agent

Independent successor to Photo Classifier. Lightroom Classic remains authoritative.

## 0.2.1 development preview
Install `ShootAgent.lrplugin` using File > Plug-in Manager > Add. Choose Library > Plug-in Extras > Export Metadata Audit. Select a destination folder. A timestamped subfolder contains keyword-counts.csv, assignments.csv, coverage.csv and COMPLETE.txt. Only use completed exports. The audit is read-only; the separate keyword creation utility requires confirmation. No network requests. Keep audit exports out of this public repository.

## Audit
Direct counts count explicit assignments; inclusive counts deduplicate descendants per photo. Includes unused keywords in the four supported branches (~WHAT, ~ATTRIBUTE, ~PHOTOGRAPHY, ~REVIEW); excludes ~WHO, ~WHERE, ~Pets, ~Occasion, ~Relationship and person-type keyword subtrees. Photo IDs are anonymous sequential identifiers within the export, not persistent identifiers. Coverage includes all catalogue records, including virtual copies and untagged photos. Capture year is SDK-derived. Inspect exports before sharing: other keyword names may contain personal information. Avoid editing the catalogue during export.

## Agreed design
- Batch is processing unit; shoot/logical group is shared context; photo is classification unit. Support mixed phone batches.
- Never modify native GPS, location fields, face regions, person or individual pet identity keywords. Derive ~WHERE capture-location keywords down to locality when reliable; new geographic keywords require approval. Provider undecided.
- Classify subjects, attributes, genres, purposes; propose title and caption. Preserve existing metadata. Rate only unrated photos (1/3/5). Explicit project context required.
- Keep operational review metadata private and separate from photographic metadata; multiple reasons visible in Lightroom, with resolution workflow.
- Use current authoritative hierarchy; additive assignments, validated IDs, approval for new keywords. Taxonomy redesign ongoing.
- Future: batch export, validated import, review interface, reverse geocoding, comparative assessment. Not implemented in 0.1.

## Acceptance testing (pending)
Use a disposable catalogue. Check plugin loads and menu runs; parent/child counts with overlapping assignments; unused keywords; duplicate leaf names; virtual copies; untagged photos; excluded branches; GPS/title/caption flags; capture year; cancellation; no catalogue changes. No live Lightroom runtime test has been performed.

## Keyword architecture utilities (0.2.0)
Install or reload the plugin. Library > Plug-in Extras offers Validate Keyword Architecture (read-only report of 107 target paths including containers), Preview Keyword Migration (read-only report of 56 advisory mappings with direct assignment counts), and Create Missing Keywords (catalogue write, explicit confirmation required).

Run validation and preview first, share report ZIPs privately, and do not run creation on the production catalogue before reviewing results and testing on a backed-up disposable catalogue. Creation only adds unblocked missing paths, with category-specific Include on Export settings and no synonyms initially; review before production use. Existing keywords, photos, assignments and protected branches are not modified by design. Additive migration of eligible mappings is implemented in 0.2.1; no removal or reassignment of original keywords. Case conflicts require manual resolution; report does not enumerate every unexpected legacy keyword or audit all export attributes. Preview counts direct assignments, not inclusive descendants or union counts. The manifest supplies versioned audit and architecture runtime messages; SDK startup errors may be outside the error handler.

Acceptance tests pending: load menus, validate exact/missing/case conflicts, compare migration counts against audit, cancel creation without writes, create on test catalogue, rerun validation and creation (idempotence), check protected metadata and export attributes. Read-only 0.2.0 reports were supplied; 0.2.1 has not been runtime-tested.


## 0.2.1 implementation update
Retain existing lowercase canonical paths for framing close-up, full body, headshot, upper body and treatment black and white, duotone, monotone; seven case-only mappings are no-ops. New descriptive photographic leaf keywords default to Include on Export true (including environment, viewpoint and effects); purpose, context, project, role and organisational containers default false. Existing export settings are unchanged. Creation does not add synonyms. Migration preview includes direct source/destination overlap and unique missing assignments per eligible destination (destination totals repeat on mapping rows; do not sum repeated totals). Apply Additive Keyword Migration only adds mappings marked COPY, MOVE or CONSOLIDATE; all others remain advisory. Original keywords retained, local attempt log and completion marker. No production write authorised by this documentation. Test on disposable backed-up catalogue before production creation or migration. Runtime testing pending; failures may leave attempted log entries, which are not proof of committed changes. Do not publish logs containing catalogue identifiers.


## 0.3.0.8 development preview
0.2.2.7 keyword creation, additive migration, post-migration preview and repeat execution were reported successful in Lightroom; audit verification is limited to exported fields. New read-only Export Classification Batch command; see [schema 1](docs/batch-contract.md). All menu and normal runtime messages now show full four-component version. Exporter requires live testing. Keep GPS, previews, captions and other private batch data out of this public repository.
