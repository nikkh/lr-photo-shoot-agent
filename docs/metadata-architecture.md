# Metadata architecture
Status: target architecture approved by photographer, 2026-12-04. Detailed vocabulary, migration and implementation remain to be completed.

## Principles
Useful retrieval, independent metadata dimensions, reliable classification, minimal human intervention. Lightroom Classic is authoritative. Preserve existing assignments and native metadata; no destructive migration without explicit approval. Retain unused keywords unless genuinely redundant. Prefer native metadata for camera, orientation, media type, capture date and rating.

## Ownership
Protect native face/person identification, individual pet identities, GPS and native location fields. Retain ~WHO and ~WHERE. Derive additive ~WHERE capture-location keywords from GPS to locality (e.g. England|West Midlands|Walsall|Aldridge or Streetly), using reliable geographic data and approval for new keywords. Conflicts require review. Geographic provider not selected.
Classifier proposes subject, attributes, photographic dimensions, context, title and caption. Preserve populated titles/captions and ratings; assign 1/3/5 only to unrated images. Project membership requires explicit context. Operational review status, categories and multiple reasons must be visible within Lightroom, private and separately resolvable.

## Approved target ~PHOTOGRAPHY
Vocabulary below is the agreed design baseline; exact casing, paths, synonyms, and migration mappings must be reconciled against a fresh Lightroom export before implementation.

### ~Genre
Multiple permitted when genuinely applicable. Genre describes photographic content and intent, not incidental objects.
- abstract photography
- architectural photography
- astrophotography
- documentary photography
- event photography
- food photography
- glamour photography
- landscape photography
- nature photography
  - botanical photography
  - fungi photography
  - wildlife photography (wild animals)
- pet photography
- portrait photography
- sport photography
- still life photography
- street photography
- travel photography

### ~Purpose
Normally one primary purpose per photo; leave unknown blank or review when materially useful.
- Photographic work: deliberate photographic/artistic intent
- Personal record: memories and experiences
- Functional record: recording or communicating information
- Photographic experimentation: equipment, technique or creative tests

### ~Technique
Focus stacking; High dynamic range; Intentional camera movement; Light painting; Long exposure; Macro; Multiple exposure; Panning; Panorama; Zoom burst.
Assign only when supported; distinguish technique from visible effect.

### ~Approach
Candid; Environmental; Frontal; Isolation; Juxtaposition; Minimalist; Posed.
Initial experimental vocabulary; multiple where appropriate. Avoid unsupported inference.

### ~Framing
Extreme close-up; Close-up; Headshot; Upper body; Full body; Wide view.

### ~Environment
Urban; Suburban; Rural; Natural; Interior; Exterior; Studio; In-car.
Multiple permitted.

### ~Treatment
Black and white; Colour; Duotone; Monotone; Sepia; specialist treatments to be reviewed.

### ~Project and ~Photographic Role
Retain. Explicit project context; role meaningful within a body of work. Existing roles Context, Detail, Primary, Relationship retained pending detailed review.

## Approved independent ~CONTEXT
Initial vocabulary, to be reconciled with existing ~WHAT/~Event and ~Occasion and legacy purpose assignments.
- ~Occasion: Birthday, Christmas, Easter, New Year, Wedding, Anniversary.
- ~Activity: Concert, Day trip, Family gathering, Holiday, Short break, Sporting event, Photography workshop.
Preserve existing personal associations; never infer personal identity. Visible events as subject matter may differ from shoot context.

## Legacy migration
Move wildlife under nature; add botanical, fungi and event genres. Move macro/light painting to technique, candid to approach, urban/rural to environment; consolidate duplicate documentary genre. Consolidate technique/effect overlaps without conflating observed effects and capture methods. Replace camera type, orientation and video keywords with native retrieval where equivalent. Review angle of view and remaining effects before deciding their destination. Separate occasion/activity from purpose; do not blindly map ambiguous historic purpose assignments. No keyword deletion or migration implemented.

## Processing
Batch is processing unit; shoot/logical group is shared context; photo is classification unit. Support coherent shoots and heterogeneous phone batches. Use metadata and visual evidence, not camera type as a proxy for intent. Classify all inspectable photos; report omissions. Propose concise titles and factual captions, without unsupported historical/species/context claims. Preserve populated metadata. Apply reliable metadata independently of outstanding review items.

## Next work
1. Establish exact paths and classification rules; reconcile existing keywords with target dimensions.
2. Produce non-destructive migration plan for explicit approval.
3. Design versioned batch/result contracts and Lightroom review metadata.
4. Implement export, validation and additive import; test in Lightroom.
5. Add geographic derivation and review resolution.
Catalogue audit remains available; detailed keyword utilisation analysis is deferred. No user catalogue data should be committed to the public repository.
