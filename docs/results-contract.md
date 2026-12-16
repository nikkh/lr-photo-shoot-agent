# Classification results contract — schema 1

**Historical contract — not applicable to current production exports.** Use the [1.0.0 classifier specification](classifier-specification-0.10.md) for current manifest capabilities and result requirements.
Development preview 0.4.0.9. Place the two result CSVs inside the original completed ShootBatch folder, retaining all original files unchanged. Both files required, even if there are no keyword additions. UTF-8 CSV; quote commas, quotes and multiline values correctly.

results.csv header:
SchemaVersion,BatchID,PhotoID,PhotoUUID,Title,Caption,Rating,ReviewCategories,ReviewReasons,ProposedKeywords

Exactly one row for every EXPORTED photo; no rows for SKIPPED photos. SchemaVersion=1, BatchID and identifiers must match original metadata. Blank Title/Caption/Rating means no change. Populate titles/captions only if originally empty; ratings only 1/3/5 for original unrated. ReviewCategories and ReviewReasons both populated or both blank; separate multiple items with newlines. ProposedKeywords lists full proposed paths, one per line; requires review reason and does not create keywords.

result-keywords.csv header:
PhotoID,KeywordPath

One row per new assignment; no duplicates or existing assignments. Path must exist in exported and live hierarchy. Only approved photographic/context target paths; subject and attribute paths must be existing assignable keywords. Geographic writes disabled until verified geocoder. No identity or review keyword writes.

Validation compares original batch IDs/UUIDs, title, caption, rating, GPS, exported keyword assignments and absence of prior plugin review status/classifiedBatch against live metadata. Apply repeats validation and compares proposed changes within write gate. Native title/caption/rating plus additive keywords and plugin metadata only. No automatic creation or removal. Existing classified records are refused in this initial implementation; reclassification and review resolution deferred.

Limitations: original batch must be retained unchanged; no cryptographic snapshot/catalogue fingerprint, develop-state comparison, local import audit log or independent post-write readback yet. Optional read failures require special attention before import; do not apply results for batches with relevant metadata read errors. SDK metadata provider/tagset registration and writes require live testing. No production writes until disposable catalogue testing succeeds. Preview privacy hardening and synonym export remain outstanding. Test invalid UUID, missing result, invalid keyword, changed title/rating/keywords, cancellation, successful import and repeated import refusal. Test metadata view and searchability. Never publish private batch data to GitHub.
