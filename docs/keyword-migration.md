# Keyword migration plan v0.1
Proposed; requires approval and live preflight. Based on the supplied 2026-12-04 keyword hierarchy, not a fresh catalogue read. Do not delete or move keywords until explicitly authorised.

## Mapping notation
P = ~PHOTOGRAPHY; C = ~CONTEXT; W = ~WHAT; A = ~ATTRIBUTE. Slash below separates path components, not literal keyword names. Unlisted leaves remain unchanged. MOVE means preserve keyword identity and assignments if supported, otherwise copy and verify before retiring source. ADD means create destination only after approval. REVIEW means no automatic reassignment. RETIRE means stop new assignment, retain historical keyword until equivalent retrieval and removal approved.

## Genre
| Source relative to P/~Genre | Destination | Action |
|---|---|---|
| wildlife photography | P/~Genre/nature photography/wildlife photography | MOVE after checking historical plant/pet assignments |
| macro photography | P/~Technique/Macro | MOVE after semantic review; close-up is not necessarily macro |
| light painting | P/~Technique/Light painting | CONSOLIDATE with legacy effect lightpainting |
| candid shot | P/~Approach/Candid | MOVE |
| urban photography | P/~Environment/Urban | COPY then REVIEW: historic genre may represent urban documentary |
| rural photography | P/~Environment/Rural | COPY then REVIEW: historic genre may represent rural documentary |
| video | native media type | RETIRE |
| food photography/documentary photography | P/~Genre/documentary photography | MERGE after checking assignments and export attributes |
| other existing genres | same path | KEEP |
Add botanical photography and fungi photography under nature photography; event photography under ~Genre. Existing nature assignments are not automatically reclassified.

## Purpose
All sources relative to P/~Purpose.
| Source | Proposed destination | Action |
|---|---|---|
| Christmas | C/~Occasion/Christmas | COPY context; purpose unknown |
| Concerts | C/~Activity/Concert | COPY context; purpose unknown |
| Day trips | C/~Activity/Day trip | COPY context; purpose unknown |
| Family | none | REVIEW; preserve family association |
| Family Birthdays | C/~Occasion/Birthday | COPY generic context; preserve family distinction |
| Family gatherings | C/~Activity/Family gathering | COPY context; purpose unknown |
| Holiday Snaps | C/~Activity/Holiday; P/~Purpose/Personal record | COPY context; REVIEW purpose |
| Interesting snaphot | none | REVIEW |
| Other Birthdays | C/~Occasion/Birthday | COPY generic context; preserve distinction |
| Personal record | same | KEEP |
| Pet snapshots | P/~Purpose/Personal record | REVIEW purpose; retain subject information |
| Photographic work | same | KEEP |
| Random Snap | none | REVIEW |
| Short breaks | C/~Activity/Short break | COPY context; purpose unknown |
| Social snapshot | P/~Purpose/Personal record | REVIEW purpose |
Add Functional record and Photographic experimentation. A/~Characteristic/record shot is REVIEW, not automatically Functional record.

## Technique and effects
P/~Effect/lightpainting -> P/~Technique/Light painting (consolidate with genre).
P/~Effect/lens zoom -> P/~Technique/Zoom burst (REVIEW whether actual zoom during exposure).
P/~Effect/long exposure -> P/~Technique/Long exposure (MOVE).
P/~Effect/panning -> P/~Technique/Panning (MOVE).
P/~Effect/panorama -> P/~Technique/Panorama (REVIEW crop versus capture).
Retain bokeh, light trail, reflection, silhouette, star trail, vignette, vintage in ~Effect as observed effects. Add other agreed techniques if absent. Do not infer technique from effect.

## Framing, viewpoint, environment, treatment
P/~Framing/close-up, full body, headshot, upper body -> same branch with approved initial capitals (rename only if needed; case-only handling must be tested).
P/~Framing/environmental -> P/~Approach/Environmental (REVIEW prior semantics).
Add Extreme close-up and Wide view.
P/~Angle Of View: retain all six existing leaves pending further review.
P/~Setting/exterior, in-car, interior, studio -> P/~Environment/Exterior, In-car, Interior, Studio (MOVE).
Add Suburban and Natural; Urban and Rural from genre mapping.
P/~Treatment/black and white -> Black and white; color image -> Colour (retain synonyms including colour image and original term); duotone -> Duotone; monotone -> Monotone; sepia toning -> Sepia (retain synonym). Preserve daguerreotype, platinotype, selenium toning and all existing synonyms/export flags.
P/~Type of Camera and P/~Orientation: RETIRE all leaves for new classification; verify native retrieval before any future removal.
P/~Project and ~Photographic Role: KEEP.

## Event and occasion
W/~Event/birthday and W/~Occasion/Birthday -> C/~Occasion/Birthday only if context established; retain subject event terms and all named birthday descendants without exporting personal names to repository.
W/~Occasion/Christmas -> C/~Occasion/Christmas; Holiday -> C/~Activity/Holiday; Long Weekend -> REVIEW (not necessarily short break); New Year -> C/~Occasion/New Year. Fathers Day and Mothers Day: retain pending vocabulary decision.
W/~Event/concert, gig -> C/~Activity/Concert if context established; marriage -> C/~Occasion/Wedding only when wedding is established. Other event leaves remain subject vocabulary; do not erase event distinctions or automatically convert visible event into shoot context.
Add remaining approved context leaves. Never infer identity or change protected branches.

## Subject taxonomy
Defer comprehensive audit. Candidate corrections only: spider outside insect; Common Loon/Great Northern Diver synonym consolidation; investigate Green Parakeet; Cat beneath Concept/people; football/soccer and filling station/gas station synonym candidates. Preserve existing assignments and export flags. No automatic merges or taxonomy pruning. Building identity versus former/current status requires separate design.

## Execution safety
1. Obtain fresh complete hierarchy including synonyms, person/export attributes and assignment counts; compare with this baseline.
2. Take verified catalogue backup; test against disposable catalogue. Generate dry-run plan with exact source/destination identities, counts, conflicts and proposed attribute changes.
3. Approve each mapping group; no automatic semantic reclassification or deletion. Create missing destinations with agreed attributes. Preserve source synonyms, export behaviour and privacy. If SDK cannot safely preserve a keyword object during move, use additive copy and manual retirement.
4. Verify per-photo assignments, inclusive counts, virtual copies, native metadata, and protected branches before and after. Check duplicate paths and collisions. Never remove a source until all associations and meaning are preserved and removal explicitly approved.
5. Refresh authoritative hierarchy; classifier uses actual live paths. Record migration log locally, not public GitHub.
6. Re-running dry run must be safe; actual migration must be idempotent or explicitly detect already applied changes.
No migration utility or catalogue changes implemented yet. Exact SDK capabilities for moves, synonyms and attributes require testing.


## 0.2.1 implementation update
Retain existing lowercase canonical paths for framing close-up, full body, headshot, upper body and treatment black and white, duotone, monotone; seven case-only mappings are no-ops. New descriptive photographic leaf keywords default to Include on Export true (including environment, viewpoint and effects); purpose, context, project, role and organisational containers default false. Existing export settings are unchanged. Creation does not add synonyms. Migration preview includes direct source/destination overlap and unique missing assignments per eligible destination (destination totals repeat on mapping rows; do not sum repeated totals). Apply Additive Keyword Migration only adds mappings marked COPY, MOVE or CONSOLIDATE; all others remain advisory. Original keywords retained, local attempt log and completion marker. No production write authorised by this documentation. Test on disposable backed-up catalogue before production creation or migration. Runtime testing pending; failures may leave attempted log entries, which are not proof of committed changes. Do not publish logs containing catalogue identifiers.
