# Photo Shoot Agent 1.3.3 | Read-only validation

Retain the old plug-in and back up the catalogue. Extract separately. In Lightroom Classic Plug-in Manager disable the earlier copy and add ShootAgent.lrplugin. The metadata schema is unchanged from 1.3.2.

Before refreshing or running maintenance, use Library > Plug-in Extras > Manage Collections… > Validate Smart Collections (read-only). Select a private output folder. Avoid editing during the scan. The command reveals CollectionValidation-*.csv. Share that one CSV for analysis. The existing Export Smart Collection audit command is unchanged.

## Reading the report

Rule records compare 38 reference definitions with the catalogue by full path. Union and intersection order is ignored. Differences can be deliberate. No reference rule means no comparison was made. The reference includes the consolidation defaults, current quality and rating rules, and intent library. Custom collections are never edited.

Photo records use catalogue-local IDs. SubjectFindings includes keyword paths. Flags are compared as token sets. Unset is distinct from different. Actual means Lightroom returned the photograph from that exact collection. Unknown means no reliable membership list. Reasons show filters and discrepancies, not proof of their cause. Videos are excluded from expected membership and their flags are not recomputed.

Expected membership covers the five subject queues only. All require green picked stills. Wildlife and botanical queues additionally require Photographic work. Missing Subject tests for an eligible direct assignment in the ~WHAT tree independently of Lightroom text matching. Protected branches and person keywords are excluded. A mismatch can reflect differences in keyword matching. Flags use the current plugin policy, so agreement cannot prove the policy itself correct. Collection reads and metadata reads are sequential.

## 17 December catalogue export

Of 48 smart collections, 29 matched, 10 had no reference and nine differed. Awaiting Assessment, Awaiting Development and Without Keywords exclude videos. Four Review queues exclude rejected photos. Awaiting AI Enrichment additionally excludes unflagged items and requires yellow. Missing Genre lacks the default Photographic work and explicit non-video filters. All five subject definitions matched. Preserve custom filters pending review.

## Validation

Lua syntax and simulated tests passed. Lightroom Classic execution remains unverified. From the extracted root run texlua tests/validation133.lua, texlua tests/parents132.lua and the two Lua tests in tests/rc2 separately. No catalogue writes are needed for validation.
