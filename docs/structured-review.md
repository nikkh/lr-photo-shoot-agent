# Structured review — issue schema 1

Every batch remains a comprehensive classification and assessment batch. When the manifest contains ReviewIssueSchema=1, return result-review-issues.csv at the ZIP root, even if it has only a header.

Header:

PhotoID,PhotoUUID,BatchID,IssueKey,Category,Reason,ProposedKeyword,IncorrectKeyword

Use one row per distinct unresolved issue. Leave the legacy ReviewCategories, ReviewReasons and ProposedKeywords columns in results.csv blank. IssueKey must be stable per photograph and issue across reclassifications: use a descriptive ASCII identifier, e.g. species-identification-leaf-warbler or replace-water-level-gauge-with-thermometer. Do not use a batch ID or a random key. Reuse keys from review-context.csv for the same issue. Do not change the category or proposed/incorrect keyword of an existing key; materially different issues require a new key. Do not manufacture a new key merely to reopen a decided issue.

Reason should explain visible evidence, plausible alternatives, uncertainty and what the human needs to decide. ProposedKeyword is a full keyword path, or blank. IncorrectKeyword is a full directly assigned keyword path for a proposed paired replacement, or blank. A proposal is not an assignment or removal instruction. Only the explicit validated correction files authorize automatic changes.

The private catalogue ledger retains open, approved, declined and manually resolved issues, first/last batch and decision date. The existing review summary fields and queue reflect only open issues. Reclassification adds genuinely new issues, retains open issues even if not mentioned again, and does not reopen matching decided issues. Legacy unresolved summaries are retained as a group rather than guessing correspondence between their text lines. Historical decisions cleared before this release cannot be reconstructed.

review-state.csv is a local stale-state snapshot and is not uploaded. review-context.csv includes stable keys, categories, keyword paths and statuses for structured issues, but not historical reasons or decision dates. Legacy grouped records are not included in that context.

Existing shared keyword approval/decline commands remain limited to a single simple New keyword issue. Paired replacements and multiple issues require the forthcoming individual resolution interface or explicit manual correction followed by Mark All Selected Reviews Resolved. No incorrect keyword is removed merely because a review proposal exists.

Use fresh exports with this release to exercise the new contract. Older results may still use legacy summary columns when the original export predates the new review schema and the live ledger is empty. No native ratings, GPS, protected keywords or existing text are changed by review reconciliation itself.


## Evidence-backed reconciliation (0.8.8)

When ReviewResolutionSchema=1, return result-review-resolutions.csv even when empty (header only):

PhotoID,PhotoUUID,BatchID,IssueKey,ResolutionType,ConfirmedKeyword,Evidence

Use the exact existing open IssueKey from review-context.csv. Supported resolution types are Keyword satisfied (the original proposed keyword is directly assigned after import and any incorrect keyword is absent) and Identification confirmed (existing Species identification or Subject identification issue, confirmed direct subject/attribute keyword, consistent with any original proposed keyword). Evidence must explain the visual features or why the original problem no longer exists. Do not close an issue merely because it was omitted from the latest results. Never automatically close an already human-decided issue. Multi-issue legacy groups must be manually reviewed. Reuse existing issue identifiers for recurring uncertainty. If an automatic closure is later contradicted, the issue can reopen; prior closure evidence is retained. For new issues, consolidate the same underlying problem into one issue; do not submit both a generic identification issue and a missing keyword issue for the same known subject. If new evidence contradicts a human decision, raise a distinct conflict issue for human review and do not automatically replace the human-confirmed assignment. Review context now includes reasons for open issues, including legacy open issues; resolved historical reasons remain private. The ledger accepts older nine-field records without a schema migration.

Automatic resolution is restricted to keyword-backed issues in this release. GPS, text-only, historical and other issues without a verifiable keyword outcome remain open for manual review. The importer verifies structural evidence and direct assignment state; visual validity is the classifier's responsibility.


## Genre reconciliation (0.8.9)

The approved genre vocabulary now includes ~PHOTOGRAPHY|~Genre|domestic animal photography, including livestock. Pet photography remains appropriate for companion animals; wildlife photography remains appropriate for wild species. Only existing exported and live approved target paths may be assigned.

Use result-removals.csv for an explicit correction of a directly assigned incorrect or redundant genre, including the legacy direct wildlife photography path. The replacement must be an approved genre and must be retained or added. Do not remove a valid genre merely because another genre is appropriate. No blanket deletion or cross-dimension migration is authorized.

For an existing open Metadata conflict issue specifically about the corrected genre, use result-review-resolutions.csv with ResolutionType=Genre corrected, ConfirmedKeyword equal to the approved replacement path, and evidence explaining why the original conflict no longer applies. The importer requires an actual validated genre replacement in the same import. Human decisions and unrelated issues remain protected by the existing reconciliation rules. Other manually added photographic vocabulary still requires explicit specification approval.

## Searchable review summary limit (0.10.0.64)
The full non-searchable structured ledger remains authoritative. Searchable summaries are limited to 511 UTF-8 bytes, with a visible continuation notice when truncated. Category overflow retains tokens required by existing Review Smart Collections; proposed-keyword presence is retained. Full reasons, paths and decisions remain in the ledger and individual review dialogue. Import preflight checks derived summary lengths. No schema or import format change. Run `lua tests/review-summary-limit.lua` from the repository root; actual Lightroom regression and failed-import recovery verification remain required.
