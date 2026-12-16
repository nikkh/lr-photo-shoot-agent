# Lightroom Photo Shoot Agent — 1.0.0

Production baseline, 16 December 2026. Graduated from beta following the user's reported processing of approximately 8,000 photographs. Lightroom Classic is authoritative.

## Install or upgrade

Download the repository ZIP, extract it and use Lightroom Classic > File > Plug-in Manager > Add to select `ShootAgent.lrplugin`, or replace the existing plugin files and reload the plugin. Keep a catalogue backup and retain the previous plugin version until the upgrade smoke test passes. The plugin identifier is unchanged. No catalogue migration or reclassification is required by this version change. The SDK version tuple is 1.0.0.0 (build zero); the production release is 1.0.0.

## Normal workflow

Prepare photographs in Lightroom, including manual People and GPS work. Select the photographs, then choose Library > Plug-in Extras > Export Classification Batch. Upload the completed ZIP privately to the classifier. Place the returned results ZIP in its original batch folder and choose Import Classification Results. Review the validation summary before applying. Use the review queue and Resolve Review Issues for unresolved proposals. Set Photographic Intent and Apply AI Ratings are explicit user actions. Administration contains maintenance and audit utilities. Manage Collections provides collection configuration.

Use the [production classifier specification](docs/classifier-specification-0.10.md) for the current capability-dependent batch and results contract. The filename is retained for compatibility with existing classifier references. The older batch and results documents are historical, not the current contract.

## Production safeguards

The existing importer, metadata schema, assessment rubric, enrichment version, keyword policy, collection definitions and plugin identifier are unchanged from 0.10.0.71. Preserve native ratings, GPS, People metadata and manual intent overrides; preserve existing titles and captions except supported explicit corrections. Never publish private catalogue exports or previews to this public repository.

## Release and maintenance

See [1.0.0 baseline and acceptance notes](docs/release-1.0.0.md). The next phase is continuous catalogue quality management, using native Smart Collections first. See the [quality roadmap](docs/catalogue-quality-roadmap.md). Historical development notes remain in the repository history and [previous roadmap](docs/production-roadmap.md).
