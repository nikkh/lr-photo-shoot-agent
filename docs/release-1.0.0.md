# Photo Shoot Agent 1.0.0 — production baseline

16 December 2026. Baseline: 0.10.0.71, commit 2ab1e95982ed30151e5ef022d3147f50e0d27eef. The user reports successful processing of approximately 8,000 photographs during beta. This is operational experience, not a claim that every classification is accurate or all possible regressions are covered.

## Scope

Version metadata, production documentation and test workflow only. No changes to catalogue-writing logic, plugin identifier, metadata schema, enrichment-1, pilot-2 assessment rubric, batch/result schema, review ledger or collection definitions. Existing batches and catalogue metadata need no migration for this release. SDK version is 1.0.0.0, display name 1.0.0. Existing four-component diagnostic formatting is retained.

## Upgrade acceptance

1. Back up the catalogue and retain 0.10.0.71.
2. Install/reload 1.0.0; confirm plugin and Administration display version.
3. Check existing metadata, review and batch history, and Smart Collections remain visible.
4. Export a small representative new batch, validate/import its results, and compare verification export with requested changes.
5. Confirm protected metadata and manual intent remain intact.
6. Confirm review and explicit rating commands still work. If an upgrade defect appears, retain evidence privately and restore the previous plugin files.

GitHub Actions runs syntax checks and all existing standalone Lua tests. These are not Lightroom SDK integration tests. Live 1.0.0 acceptance remains pending until performed.

## Permanent regression register

| Failure encountered during beta | Required validation |
|---|---|
| Missing location record | Exact exported photo coverage for mandatory CSVs |
| Invalid intent confidence | High or Uncertain only |
| Attempted replacement of existing title/caption | Blank when preserving; separate supported correction |
| Conflicting viewpoint/inclination | At most one direct assignment per dimension |
| Legacy review columns populated | Empty with structured review capability |
| Legacy/unapproved photographic keyword | Current approved vocabulary as well as export membership |
| Replacement proposal missing distinct keyword | Nonempty distinct proposed path whenever incorrect path supplied |
| Unknown intent photo / wrong batch | Exact photo ID, UUID and batch ID correspondence; verify original folder |
| Intent uncertainty unexpectedly producing Undetermined | Test effective intent and manual override precedence |

These cases are mandatory preflight checks; the existing standalone tests do not exercise the complete ZIP importer. A standalone result validator and end-to-end negative fixtures remain future work. No private catalogue data should be used as public fixtures.
