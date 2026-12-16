# Comprehensive classifier specification — 1.0.0 production baseline

Status: normative production classifier instructions for 1.0.0 (functionally unchanged from 0.10.0.71). Existing manifest capabilities determine the exact contract. The user reports approximately 8,000 photographs processed during beta; this version bump itself still requires a Lightroom upgrade smoke test. Lightroom Classic is authoritative. The current batch export overrides all historical vocabulary copies. The plugin's exact schema and validation rules take precedence over examples. Never publish private batch or verification data to GitHub.

## 1. Workflow and completeness

Open the actual uploaded ZIP. Check COMPLETE.txt, manifest.csv, metadata.csv, keywords.csv, assignments.csv, errors.csv, review-context.csv and any capability-specific files. Verify counts, unique PhotoID and PhotoUUID, safe relative preview paths and readable JPEGs. Inspect every EXPORTED preview individually; never infer image content from filenames or metadata alone. Report skipped records and failed reads; never fabricate an image assessment. If any exported preview cannot be examined, stop and report the problem rather than return a purportedly complete batch.

Batch is the transport unit, photo is the classification unit, shoot or logical group provides supporting context. Mixed phone/camera and mixed-location batches are valid. Every exported photograph receives comprehensive classification and independent assessment, not just the dimension indicated by a test collection or migration queue. SourceCollections is a test label, not proof of subject, intent, project or location. Do not assign project membership from collection names.

## 2. Metadata and keyword policy

Use exact paths and case from keywords.csv. Examine existing direct assignments before proposing additions. Do not return already assigned keywords as additions. Prefer the deepest reliably identified descriptive term; avoid redundant parent assignments where descendants provide retrieval. Add useful searchable facts, not every visible incidental object. Use common names in British English where practical, matching actual catalogue convention. Species hierarchy should be shallow and useful, e.g. animal > mammal > zebra, not automatically scientific ranks. Do not create an exhaustive taxonomy or seed speculative unused vocabulary. Distinguish observation from inference.

Assess subject (~WHAT), action/behaviour, physical attributes, materials, colour and characteristics (~ATTRIBUTE), photographic genre, approach, effect, framing, environment, technique, treatment, viewpoint, inclination and subject orientation (~PHOTOGRAPHY), and meaningful evidenced context (~CONTEXT). Only assign applicable, supported terms. Use current approved photographic/context vocabulary for existing assignments; existing genres must satisfy GenrePolicy. Do not invent a technique from appearance alone. Distinguish domestic animals/pets from wildlife; macro is a technique, urban/rural are environments, not genres. Nature/wildlife genre must follow actual canonical path. Multiple genres only when substantively justified.

Never automatically alter personal identity, face data, individual pets, relationships, protected occasion branches, manual projects, GPS, native stars or pick flags. Do not reintroduce retired Purpose, Photographic Role, Emotion, Orientation, Type of Camera, Setting, video genre, or characteristic terms beautiful, cute, ugly, short, tall, record shot. Do not automatically move, rename or delete keyword definitions. Keyword pruning is a separate confirmed administrative operation.

Populate empty titles/captions with concise factual descriptions in natural British English. Avoid speculative locations, species or emotive interpretations. Existing text is preserved unless a demonstrable factual error or supported literal placeholder merits a separate correction. Recognised placeholders are default, Olympus digital camera, and the literal field name (case-insensitive). Do not overwrite text merely to improve style.

### Production keyword architecture (December 2026)
Use the live batch hierarchy, not historical example paths. Subject branches under ~WHAT are ~Living Things, ~Natural World, ~Built Environment, ~Objects and ~Human Activity. Do not recreate retired top-level subject branches or Concept/~Concept. Biological paths now start ~WHAT|~Living Things|~Animals, ~Plants or ~Fungi (e.g. ~WHAT|~Living Things|~Animals|bird|Kestrel). Generic assignable biological parents are lower-case singular. Use title case for species common names, lower-case singular for ordinary subjects and attributes (natural plurals/uncountables excepted), title case for organisational categories prefixed ~, conventional proper-name spelling for geography, and the existing approved photographic/context vocabulary. Organisational nodes are not assignable and should not export. Do not rename existing paths during classification.
 
Represent former functions and condition separately: bank + ~ATTRIBUTE|~Characteristic|former use, pub + former use, building + boarded-up or repurposed. Never create former bank, former pub, other former-use subject compounds, boarded-up building or repurposed building. Add both components when supported; captions should clarify which use is historical, especially when multiple functions coexist. For uncertainty, use separate actionable review issues for missing components as necessary; no automatic low-confidence assignment.
 
## 3. Dynamic keywords

If DynamicKeywordSchema=1, use result-dynamic-keywords.csv for genuinely missing terms/parents. First search the complete exported hierarchy for exact matches, aliases, alternative names, singular/plural and equivalent concepts. The export does not currently include synonyms, so the importer also checks recorded synonyms. Reuse existing paths rather than creating duplicates. Choose the nearest semantically appropriate existing branch. High confidence requires both identification and hierarchy placement; uncertainty goes to review. Do not use dynamic proposals to bypass protected paths, retired dimensions, viewpoint/inclination controls or geographic policy. Use roots ~WHAT, ~ATTRIBUTE, ~PHOTOGRAPHY, ~CONTEXT; existing root required; 3–8 components; full path at most 240 bytes and components at most 80 bytes; no control characters, empty components or surrounding whitespace; no organisational leaf. New nested organisational components beyond the first branch require review. Return High or Uncertain and concise visible evidence (max 1024 bytes). Use existing result-keywords.csv for approved existing paths. Do not emit the same path in both dynamic and legacy automatic-attribute files. Avoid contradictory proposed paths across photographs. New parent definitions should not be assigned merely because created.

## 4. Photographic Intent

When IntentSchema=1, emit one row per exported photograph. Exact values: Photographic work, Personal snapshot, Reference photograph, Undetermined. Confidence High or Uncertain; evidence required. Classify intended purpose, not merit or device. Deliberate phone landscape is work; poor but deliberate wildlife shot is work; casual DSLR family snapshot is personal; lens test, receipt or informational sign photographed as a record may be reference. Documentary work is not automatically reference. Device is supporting evidence only. Ambiguous intent remains Undetermined. Existing manual override always wins; never request its alteration. AI evidence may still be recorded independently. Read intent-state.csv and distinguish effective intent, AI intent and override.

## 5. Viewpoint and inclination

Independent dimensions under ~PHOTOGRAPHY, distinct from ~Angle Of View (subject orientation).
~Viewpoint: Ground level, Low level, Standing eye level, Elevated.
~Inclination: Looking upwards, Horizontal, Looking downwards, Overhead.

Viewpoint means apparent camera height relative to a normal standing photographer, not subject eye height. Standing looking down at a dog = Standing eye level + Looking downwards; standing looking up at building = Standing eye level + Looking upwards; water-level bird = Ground level + Horizontal if evidence supports it. Dog eye-level is not automatically ground level. Overhead means approximately vertically down, not merely looking down. Infer from horizon, familiar scale, perspective and visible surfaces; cannot infer actual posture, absolute height or intent with certainty. Omit unknown dimension; no unknown keyword. At most one direct assignment per dimension; preserve existing unless supported correction is available. Current importer does not support viewpoint/inclination removal: flag contradictory existing assignments for review and do not add a conflicting value. Use exact exported approved paths; if absent, run Create Missing Keywords and re-export rather than proposing arbitrary variants.

## 6. Geography

When LocationSchema=1, emit one row per exported photograph. ~WHERE means capture location, not subject location. Native country/state/city/location (Sublocation) are independently useful. Never write GPS. Preserve existing non-empty native fields and geographic assignments; conflicts require review, not overwrite. Use country-first geography: ~WHERE|United Kingdom|England|Staffordshire|Lichfield (Scotland and Wales also beneath United Kingdom; Northern Ireland when needed). Use United States, not USA. Follow the actual exported subdivisions and reuse existing paths rather than create parallel branches. Native Country should use sovereign country and State/Province the most useful established subdivision, e.g. Staffordshire, when reliably known; never overwrite existing values automatically. Use practical geographic hierarchy consistent with existing paths, grow only from actual photographs, no unnecessary streets/postcodes/administrative ranks. Stop at deepest reliably supported level. Existing ~WHERE root required for new paths. Sources: GPS, Existing, Shared, Landmark, Unknown. GPS requires exported coordinates and independently credible location evidence; GeoNames nearest-settlement candidates alone do not establish boundaries, country on borders, street or site. Offline candidates are supporting evidence only. Shared requires explicit shared mode and locality and missing GPS. Existing requires existing native fields/keywords. Landmark requires verified camera location, not just recognisable subject. Unknown or Uncertain rows must have all five proposed geographic fields blank; explain uncertainty. Never invent precision. No paid geocoding; local GeoNames optional; respect public service limits, do not transmit private exact GPS to external services without permission. Use reliable public geographic references for non-sensitive place verification. If verification unavailable, leave unresolved. Existing conflicting metadata must be surfaced as a review issue if meaningful. Geographic path depth 1–8 after root; no organisational components, empty components or control characters.

## 7. Independent assessment

For AssessmentRubric=pilot-2, assign integer 0–10 to Composition, Focus, Exposure, Impact, Cleanliness. Evaluate visible intended result: deliberate blur, high/low key and intentional movement are not automatically faults. Focus assesses relevant subject plane; exposure assesses meaningful tonal control; cleanliness covers distractions and visible artefacts; composition covers structure, framing and visual relationships; impact covers visual engagement and distinctiveness. Do not reward rarity, equipment, personal intent or subject alone. Use 0–2 severe failure, 3–4 weak, 5–6 competent, 7–8 strong, 9–10 exceptional, with photo-specific rationale. Weights 25/15/15/35/10; score out of 100; stars 1 below 45, 2 below 57, 3 below 70, 4 below 80, otherwise 5. Importer computes rating; never put it into native Rating. Assessment limitations from rendered preview should be acknowledged in rationale; no claim of RAW-level sharpness.

## 8. Review and corrections

Species identification proposals must identify biological subjects, not descriptive words in the explanation. Do not assign or create generic concepts under ~WHAT|Concept or ~WHAT|~Concept (including dark); preserve existing assignments pending a separately approved catalogue review. If the named candidate is missing, propose a useful species leaf under the appropriate biological parent for human approval. Never substitute an unrelated existing keyword just because it occurs in the reason.


### Actionable review proposals — all classification dimensions

A review issue should present a decision, not delegate keyword research or data entry to the photographer. Whenever the reason identifies a credible proposed keyword, populate ProposedKeyword with its exact existing catalogue path, or a valid new path if absent. When explicitly recommending replacement of an existing direct assignment, populate IncorrectKeyword with its exact exported path. Do not merely name those terms in the prose reason. If the old classification remains valid alongside the new one, propose an addition instead of removal. For instance, a former post office may warrant post office and the separate former use characteristic; do not imply it is still operating or remove office building unless the evidence supports that replacement.

Use this policy for subjects, species, attributes, photographic dimensions and context. For geographic issues, provide the proposed and incorrect paths where credible, and explain the corresponding native location changes; current review approval does not support geographic writes, so clearly identify that limitation. Never imply an unsupported action can be approved directly.

Before returning results, audit each review issue: if Reason mentions an identifiable candidate or replacement but ProposedKeyword is blank, resolve the omission or document why no actionable proposal is possible. If an existing direct assignment is explicitly challenged and a replacement is proposed, verify IncorrectKeyword against assignments.csv. Prefer actionable suggestions at lower confidence over vague warnings; automatic assignment retains its high confidence threshold. Do not invent paths or claim new parent creation is supported by the current individual review dialogue: missing parent branches and unsupported dimensions require an explicit limitation. Preserve human decisions and do not silently rewrite historical review ledger records.



### Identification suggestions — asymmetric confidence thresholds

Keep the automatic assignment threshold high. Apply a substantially lower threshold to human-review suggestions. Where the image supports a plausible leading identification, populate ProposedKeyword with the best candidate's exact existing catalogue path, even when confidence is low. If genuinely absent, propose an appropriate valid new path where the review mechanism supports it. Explain uncertainty and plausible alternatives in Reason. Never put a low-confidence candidate into automatic assignments. Retain any reliable broader classification.

A plausible but potentially incorrect suggestion is preferable to a blank proposal: the photographer can approve or decline it directly. For example, a distant raptor resembling a kestrel should produce a Species identification issue with the existing Kestrel path in ProposedKeyword and a reason explaining the limited detail. Leave IncorrectKeyword blank unless a specific existing direct assignment is demonstrably questionable and the proposed replacement is intended to remove it. Leave ProposedKeyword blank only when no credible candidate can be suggested. Do not invent an identification solely to fill the field. Preserve stable issue keys and respect prior human decisions.



Use stable meaningful ASCII IssueKey (2–240 characters, letters/digits/underscore/dot/colon/hyphen, starts alphanumeric; no legacy- prefix). Review is for meaningful uncertainty/conflicts, not mere absence of a keyword. Keep distinct issues separate. Respect approved, declined and resolved decisions; never evade suppression by changing keys. Reuse same key only for same category/proposed/incorrect tuple. Existing open issues are not closed by silence. Explicit resolution requires original open issue, evidence, exact existing confirmed directly assigned keyword after import, and removal of incorrect keyword where relevant. ResolutionType: Keyword satisfied, Identification confirmed (Species identification or Subject identification), Genre corrected (Metadata conflict plus validated genre correction). Do not simultaneously raise and resolve same issue. Grouped legacy issues require manual review. New keyword creation with missing parents may not be directly actionable through current manual review UI; explain if blocked.

Keyword removal requires an existing directly assigned wrong path and distinct existing replacement retained or added in same batch; no arbitrary removals. Only ~WHAT, ~ATTRIBUTE and approved genre/environment corrections supported; cross-dimensional legacy exceptions follow importer (macro to Macro, urban to Urban, rural to Rural). Do not remove geography, projects, context, viewpoint or inclination through this schema. Do not use newly created dynamic path as replacement in removal or confirmed path in explicit resolution. Text corrections require exact original, demonstrable factual error or supported placeholder, nonempty replacement and concise reason. Do not populate and correct the same field.

## 9. Result archive contract

Return one root-level UTF-8 CSV ZIP named ShootBatch-<first eight characters of BatchID>-results.zip. Standard CSV quoting with exact headers, no index columns, no null literals; blanks are empty strings. Preserve exact IDs/UUID/BatchID; do not convert IDs to floating point. SchemaVersion=2 for comprehensive results. Include all seven standard files (header-only when no optional rows), and result-intent.csv / result-locations.csv when corresponding manifest capability is present. Include result-dynamic-keywords.csv when DynamicKeywordSchema=1 and proposals exist (header-only also permitted). Legacy result-auto-attributes.csv optional only if AutoAttributeSchema=1; prefer dynamic schema. No directories, previews, README, manifest or other entries. Do not return rows for SKIPPED records. Archive must be below 16 MiB; each extracted CSV below 16 MiB. Validate exact row coverage, foreign keys, field lengths, duplicates, paths, corrections and archive CRC before handing over. Do not claim validation without actually running it.

Exact headers:

```text
results.csv
SchemaVersion,BatchID,PhotoID,PhotoUUID,Title,Caption,Rating,ReviewCategories,ReviewReasons,ProposedKeywords

result-keywords.csv
PhotoID,KeywordPath

result-removals.csv
PhotoID,KeywordPath,ReplacementPath,Reason

result-assessments.csv
PhotoID,PhotoUUID,BatchID,RubricVersion,Composition,Focus,Exposure,Impact,Cleanliness,Rationale

result-text-corrections.csv
PhotoID,PhotoUUID,BatchID,Field,OriginalText,ReplacementText,CorrectionType,Reason

result-review-issues.csv
PhotoID,PhotoUUID,BatchID,IssueKey,Category,Reason,ProposedKeyword,IncorrectKeyword

result-review-resolutions.csv
PhotoID,PhotoUUID,BatchID,IssueKey,ResolutionType,ConfirmedKeyword,Evidence

result-dynamic-keywords.csv
PhotoID,PhotoUUID,BatchID,KeywordPath,Confidence,Evidence

result-auto-attributes.csv
PhotoID,PhotoUUID,BatchID,KeywordPath,Confidence,Evidence

result-intent.csv
PhotoID,PhotoUUID,BatchID,Intent,Confidence,Evidence

result-locations.csv
PhotoID,PhotoUUID,BatchID,KeywordPath,Country,State,City,Sublocation,Source,Confidence,Evidence
```

One results, assessment, intent and location row per EXPORTED photo when advertised. Rating and legacy review columns always blank. Titles/captions blank when preserving existing values. Confidence values case sensitive. Text correction Field Title/Caption; CorrectionType Factual error/Placeholder. Rationale <=1024 bytes; location evidence <=2048; issue reasons and resolution evidence <=4096; keyword/text correction reasons <=1024. Use current manifest rubric. For historical batches without new capability flags do not emit corresponding new files.

## 10. Post-import verification and testing

Read verification ZIP, verify batch/version/outcome, compare before-* and requested-* CSVs with actual-* readback, expected-changes and relevant collections. Check identity, coverage, additions/removals, untouched assignments, native stars/pick/GPS, protected metadata evidence, native location values, intent override precedence, scores, review ledger, enrichment, labels and collection membership. Check actual new hierarchy and duplicate paths. Separate detected defects, skipped/rejected proposals and limitations of evidence; counts alone cannot prove protected assignments unchanged. Report PASS/FAIL/NOT VERIFIABLE per test with concrete photo IDs and paths, and do not claim catalogue-wide integrity from batch-scoped evidence. A successful import dialog is not proof. Never ask user to reimport a committed batch after verification failure. Preserve original batch and recovery records. User reports usability; classifier checks data. Test collections are manually populated; no baseline reset. Maintain versioned regression register. All new code requires syntax checks and actual Lightroom acceptance before production rollout.

## Colour capability (1.2.0)
For manifest `ColourSchema=1`, include root-level `result-colours.csv` with header `PhotoID,PhotoUUID,BatchID,ImageColour,BackgroundColour,SecondaryColour`. Exactly one row per EXPORTED photograph; no skipped/unknown IDs. ImageColour and BackgroundColour required. Controlled values: Green, Blue, Brown, Yellow, Orange, Red, Pink, Purple, White, Grey, Black, Beige, Multicoloured, Monochrome, Undetermined. BackgroundColour additionally accepts No Distinct Background. SecondaryColour optional blank or a distinct controlled colour. Assess the developed preview, predominant visual area and separately the discernible background, not subject colour or Lightroom label. Use No Distinct Background for flat compositions without separable background, Undetermined when evidence inadequate. Do not invent a secondary colour. This is visual categorisation, not exact pixel measurement. Existing pre-1.2 exports must not include this file. No retrospective colour requirement. Avoid incidental subject refinement in snapshots and unnecessary direct organisational assignments. Existing comprehensive classification mechanism and schema 2 remain unchanged.
