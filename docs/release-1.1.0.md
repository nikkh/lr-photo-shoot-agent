# 1.1.0 — Continuous Catalogue Quality Management

Integrated release on the user-installed and smoke-tested 1.0.0 baseline. The 1.0.0 automated Lua workflow also passed. Native Smart Collections first; no scripted membership collections introduced.

## Setup

1. Back up catalogue; retain 1.0.0 files.
2. Install/reload 1.1.0. Metadata provider adds two private fields (schema 7); all existing field IDs preserved.
3. Manage Collections > Configure Catalogue Quality Smart Collections. Existing conflicting names/rules are retained, not overwritten.
4. Administration > Quality — Audit entire catalogue subject keywords. Choose a private CSV destination. Progress is cancellable between 200-record groups; completed groups remain. The completion marker distinguishes full reports from interrupted reports.
5. Subject Quality - Not Audited shows records without cached indicators. Subject queues derive from exact direct assignments, not inherited membership. Audit flags are snapshots; manually edited keywords or hierarchy changes require Refresh selected subject keywords or another full audit. Import refreshes the imported records. New children can affect existing photos outside the imported batch; use full audit after hierarchy changes. No claim of live SDK keyword-change observation.

## Functions

- Direct parent, unresolved, potentially redundant, organisational parent queues. Recursive scope is ~WHAT only, excluding protected identity/occasion/project subtrees.
- Unidentified birds/mammals/insects/plants/fungi and other unresolved subjects are candidates, not proof of missing species. Category flags use branch/ancestor naming conventions; unrecognised branches appear under Other.
- Intent queues use native metadata rules. Likely Photographic Work is an approximate native keyword-text search; the corrective command independently requires an exact directly assigned approved genre, unresolved intent and no manual override.
- Resolve selected intent from genre previews eligible count and requires confirmation, records a manual override and recovery journal. Existing AI evidence is retained.
- Rating comparisons use nested native rating/AI-rating rules, include unrated native photos if AI rated, exclude unassessed. Existing Apply AI Ratings remains the explicit corrective command.
- Review redundant parent assignments operates on selected photos and one chosen parent path at a time. Requires confirmation that parent does not describe an additional unidentified subject. Revalidates direct assignments and preserves descendants; recovery journal provided. Organisational and unresolved assignments not automatically removed.
- Existing unused keyword preview, legacy audit and hierarchy validation are retained. No automatic definition deletion or restructuring added.

## Consolidated acceptance test

Use backed-up test catalogue; confirm existing metadata, ratings, People, GPS, review/batch history and collections survive upgrade. Configure collections twice (no duplicates). Compare a parent-only bird, bird + Kestrel, Kestrel only, nested descendant, organisational assignment, and protected identity keyword against direct assignments. Check report and subject queues. Edit keywords manually, refresh selected; check import refresh. Test cancellation and rerun. Compare native rating queues with known ratings (including 0 and no AI rating). Check intent queues, test selected genre reconciliation including manual overrides and ambiguous genres; verify journal and recovery. Preview and cancel parent removal, then approve on a known redundant assignment and check descendant preserved and recovery. Check unused keyword preview. Verify normal export/import and post-import verification.

Standalone Lua tests cover pure policies and generated rating-rule truth tables; actual Lightroom Smart Collection matching, metadata migration and write operations require live acceptance. Geographic integrity and full standalone result validator are deferred to 1.2.0.
