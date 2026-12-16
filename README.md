# Lightroom Photo Shoot Agent — 1.1.2

Production baseline 1.0.0 accepted; integrated catalogue quality release 1.1.0. Graduated from beta following the user's reported processing of approximately 8,000 photographs. Lightroom Classic is authoritative.

## Install or upgrade

Download the repository ZIP, extract it and use Lightroom Classic > File > Plug-in Manager > Add to select `ShootAgent.lrplugin`, or replace the existing plugin files and reload the plugin. Keep a catalogue backup and retain the previous plugin version until the upgrade smoke test passes. The plugin identifier is unchanged. No photographic reclassification is required. Back up before the additive metadata-provider upgrade. The SDK version tuple is 1.1.2.0 (build zero). Two private subject quality fields are added; existing field IDs remain unchanged.

## Normal workflow

Prepare photographs in Lightroom, including manual People and GPS work. Select the photographs, then choose Library > Plug-in Extras > Export Classification Batch. Upload the completed ZIP privately to the classifier. Place the returned results ZIP in its original batch folder and choose Import Classification Results. Review the validation summary before applying. Use the review queue and Resolve Review Issues for unresolved proposals. Set Photographic Intent and Apply AI Ratings are explicit user actions. Administration contains maintenance and audit utilities. Manage Collections provides collection configuration.

Use the [production classifier specification](docs/classifier-specification-0.10.md) for the current capability-dependent batch and results contract. The filename is retained for compatibility with existing classifier references. The older batch and results documents are historical, not the current contract.

## Catalogue quality

See [1.1.0 setup and consolidated acceptance test](docs/release-1.1.0.md). Configure the native Smart Collections in Manage Collections, then run the full subject keyword audit in Administration. Refresh selected records following manual keyword edits. Existing metadata and collections are retained.

## Production safeguards

The classification contract, assessment rubric, enrichment version, keyword policy and plugin identifier are unchanged. Subject quality indicators are refreshed after import. Preserve native ratings, GPS, People metadata and manual intent overrides; preserve existing titles and captions except supported explicit corrections. Never publish private catalogue exports or previews to this public repository.

## Release and maintenance

See [1.0.0 baseline and acceptance notes](docs/release-1.0.0.md). The next phase is continuous catalogue quality management, using native Smart Collections first. See the [quality roadmap](docs/catalogue-quality-roadmap.md). Historical development notes remain in the repository history and [previous roadmap](docs/production-roadmap.md).

## 1.1.1 workflow scope

Run Manage Collections > Configure Catalogue Quality Smart Collections after upgrading. Existing unchanged 1.1.0 quality rules are updated in place to require picked, green, non-video records. No re-audit required. Custom rules are retained and reported. Existing workflow, review and original rating collections remain unchanged.

## 1.1.2 identification completeness

Recognise sufficiently identified descriptive parents (including mammal > dog) even when they have children. Administration > Quality — Configure identification completeness allows catalogue-specific overrides. Run a full subject audit after upgrade or policy change. See [release notes](docs/release-1.1.2.md).
