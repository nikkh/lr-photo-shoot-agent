# Lightroom Photo Shoot Agent

Independent successor to Photo Classifier. Lightroom Classic remains authoritative.

## 0.1.0 development preview
Install `ShootAgent.lrplugin` using File > Plug-in Manager > Add. Choose Library > Plug-in Extras > Export Metadata Audit. Select a destination folder. A timestamped subfolder contains keyword-counts.csv, assignments.csv, coverage.csv and COMPLETE.txt. Only use completed exports. No catalogue writes or network requests. Keep audit exports out of this public repository.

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
