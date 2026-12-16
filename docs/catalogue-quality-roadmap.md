# Continuous Catalogue Quality Management

Production baseline 1.0.0; proposed future functionality, not implemented by the version bump.

Native Lightroom first: use Smart Collections wherever rules express the condition. Prefer Smart Collections using existing metadata over new fields. Where recursive or cross-photo analysis cannot be expressed natively, investigate SDK change detection and use minimal derived metadata or explicit read-only audits. Script-maintained ordinary collections are a last resort. Do not change existing collection definitions automatically.

- 1.1.0: recursive direct parent assignment audit in ~WHAT; distinguish unresolved, potentially redundant and organisational parents. Species identification views, preferably Smart Collections. Avoid treating all parent assignments as errors.
- 1.2.0: intent not assessed versus uncertain, likely photographic work using genre evidence, controlled bulk reconciliation preserving manual overrides; rating agreement, promotion, demotion and significant discrepancy via native nested rules.
- 1.3.0: preview and confirm redundant parent cleanup, unused keyword definitions, legacy vocabulary and hierarchy audit; no automatic deletion or merging.
- 1.4.0: geographic integrity, suspect repeated GPS, conflicts, missing native fields; never automatically modify GPS.

Alongside all releases: standalone results validator, regression fixtures, improved error diagnostics, assessment consistency and duplicate detection. Preserve the everyday per-shoot workflow and human decisions. Lightroom is authoritative. Release sequence is provisional.
