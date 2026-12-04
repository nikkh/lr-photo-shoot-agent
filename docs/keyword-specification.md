# Keyword specification v0.1
Status: proposed migration specification based on approved architecture and 2026-12-04 Lightroom keyword export. No catalogue changes authorised by this document.

## Paths and conventions
Pipe separates hierarchy components. Preserve existing canonical spelling/case unless explicitly mapped. Categories beginning ~ are organisational, not assignments. Assign most specific justified keyword; ancestors are implicit for inclusive retrieval. Multiple values allowed except primary purpose. No forced coverage. All new paths require approved provisioning in Lightroom before import. Fresh catalogue export governs actual available paths.

## Controlled vocabulary
All paths in this section are relative to ~PHOTOGRAPHY unless stated otherwise. Each listed leaf is a valid classification target; nature photography also permits direct assignment for broader natural subjects.

### ~Genre
- abstract photography: form, colour or pattern takes precedence over recognisable subject.
- architectural photography: built form or architectural detail is the photographic focus.
- astrophotography: celestial objects or astronomical phenomena are the focus.
- documentary photography: purposeful record or interpretation of real-world conditions, events or people; not every factual snapshot.
- event photography: purposeful coverage of an event.
- food photography: food presentation or preparation is the photographic focus.
- glamour photography: deliberate glamour-oriented depiction of a person; do not infer from appearance alone.
- landscape photography: spatial character of a landscape is the focus.
- nature photography: natural phenomena, habitats or natural history not adequately described by a narrower genre.
- nature photography|botanical photography: plant-focused depiction, including cultivated plants when treated botanically.
- nature photography|fungi photography: fungi-focused depiction.
- nature photography|wildlife photography: wild animals as focus; no plant-only images; captive wild animals may qualify when context is clear, without implying free-ranging status.
- pet photography: companion animals as focus.
- portrait photography: depiction of an individual or group as the focus.
- sport photography: sporting action or purposeful coverage of sport.
- still life photography: arranged or deliberately studied inanimate subjects; may include cut flowers.
- street photography: public-life observation, not simply a photograph containing a street.
- travel photography: purposeful depiction of a destination, culture or travel experience, not merely taken while travelling.

### ~Purpose
- Photographic work: deliberate aesthetic, documentary or artistic work.
- Personal record: memories of people, places, experiences.
- Functional record: practical information, e.g. receipts, meter readings, repairs.
- Photographic experimentation: equipment tests, technique trials or creative exercises.
One primary purpose normally. Context may supply group defaults but never override conflicting evidence. Rating, camera and genre are not proxies for intent. Unknown stays blank unless review is worthwhile.

### ~Technique
- Focus stacking: confirmed focus composite.
- High dynamic range: confirmed HDR capture/merge, not merely wide tonal range.
- Intentional camera movement: deliberate camera motion supported by context or compelling evidence.
- Light painting: deliberate illumination or drawing with light during exposure.
- Long exposure: exposure prolonged relative to subject motion or creative objective; use EXIF and visual evidence.
- Macro: evidence of close reproduction or confirmed macro setup, not merely a close-up or macro lens.
- Multiple exposure: confirmed multiple-exposure capture/composite.
- Panning: camera follows moving subject, supported by directional blur and context.
- Panorama: confirmed panoramic capture/merge or known panoramic process, not simply wide crop.
- Zoom burst: deliberate focal length change during exposure.
Keep observed effects separate from capture techniques.

### ~Approach
- Candid: unposed observed moment.
- Environmental: meaningful surroundings contextualise the subject.
- Frontal: intentionally straight-on depiction.
- Isolation: subject visually separated from surroundings.
- Juxtaposition: meaningful contrast or relationship between elements.
- Minimalist: reduced visual elements and deliberate simplicity.
- Posed: deliberate subject arrangement supported by evidence.
Experimental vocabulary; use sparingly and allow multiple where justified.

### ~Framing
Extreme close-up (small detail dominates); Close-up (subject or portion fills frame); Headshot (head/shoulders); Upper body (torso framing); Full body (whole figure); Wide view (scene or surroundings dominate). Usually one per primary subject; no forced assignment.

### ~Environment
Urban; Suburban; Rural; Natural describe setting character. Interior; Exterior; Studio; In-car describe immediate setting. Multiple allowed. GPS alone does not determine environment.

### ~Treatment
Black and white; Colour; Duotone; Monotone; Sepia. Use rendered preview; specialist process only when confirmed. Do not label sepia as black and white by default.

### ~Project / ~Photographic Role
Retain Meanwhile and existing Context, Detail, Primary, Relationship. Assign project only from explicit context; role only with project context and meaningful function.

## ~CONTEXT
~CONTEXT|~Occasion|Birthday, Christmas, Easter, New Year, Wedding, Anniversary.
~CONTEXT|~Activity|Concert, Day trip, Family gathering, Holiday, Short break, Sporting event, Photography workshop.
Each comma-separated value is a separate leaf. Apply only where evidence establishes the shoot circumstance. Visible event subject and shoot context may coexist; do not infer named participants. Mixed batches group by supported time/location/content relationships; no propagation across unrelated photos.

## Retained legacy dimensions pending resolution
Keep ~Angle Of View and its existing back view, bottom view, front view, profile, side view, top view. These describe viewpoint, unlike deliberate Frontal approach. Keep ~Effect for observed bokeh, light trail, reflection, silhouette, star trail, vignette and vintage pending vocabulary review. Preserve specialist treatments daguerreotype, platinotype and selenium toning; do not infer physical processes from appearance. No automatic assignment to retired camera type, orientation or video terms. Existing metadata remains intact.

## Other metadata
~WHAT and ~ATTRIBUTE: use live hierarchy, relevant subjects/attributes only; precise identification only when justified. ~WHERE: capture location to locality where reliable, additive, never alter GPS/native fields; new paths require approval. ~WHO and individual pet identity untouched. Titles and captions proposed, populate empty native fields only; factual and concise. Ratings 1/3/5 only if unrated. Review reasons separate from caption, multiple per photograph, filterable in Lightroom. Preserve all existing user metadata and review decisions.

## Acceptance examples
- Kingfisher fishing: wildlife; Photographic work if supported; species/action keywords; no invented technique.
- Wild orchid close-up: botanical; Close-up; Macro only with evidence.
- Studio cut tulip: still life, botanical only if plant-focused; Studio.
- Family outside cathedral: Personal record if confirmed; not automatically architectural.
- Former pub for Meanwhile: documentary and architectural if both relevant; Photographic work; project explicit; Frontal if evident.
- Receipt: Functional record; genre optional.
- Lens test wall: Photographic experimentation; no automatic architectural genre.
- Mixed phone month: separate logical groups; no blanket purpose or genre.

## Scope boundary
This is the photographic/context vocabulary specification, not a rewrite of the entire subject taxonomy. Biological errors, duplicate subject terms and building status semantics require a separate controlled audit. Migration mappings are in keyword-migration.md.


## 0.2.1 implementation update
Retain existing lowercase canonical paths for framing close-up, full body, headshot, upper body and treatment black and white, duotone, monotone; seven case-only mappings are no-ops. New descriptive photographic leaf keywords default to Include on Export true (including environment, viewpoint and effects); purpose, context, project, role and organisational containers default false. Existing export settings are unchanged. Creation does not add synonyms. Migration preview includes direct source/destination overlap and unique missing assignments per eligible destination (destination totals repeat on mapping rows; do not sum repeated totals). Apply Additive Keyword Migration only adds mappings marked COPY, MOVE or CONSOLIDATE; all others remain advisory. Original keywords retained, local attempt log and completion marker. No production write authorised by this documentation. Test on disposable backed-up catalogue before production creation or migration. Runtime testing pending; failures may leave attempted log entries, which are not proof of committed changes. Do not publish logs containing catalogue identifiers.
