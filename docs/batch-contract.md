# Classification batch contract — schema 1

**Historical contract — not applicable to current production exports.** Use the [1.0.0 classifier specification](classifier-specification-0.10.md) for current manifest capabilities and result requirements.
Implemented export in 0.3.0.8; importer and result schema not implemented.

Export selected Lightroom catalogue records to a private local folder. Manually ZIP the entire completed folder for upload. No network requests or catalogue writes. No automatic ZIP creation in this release. Do not commit batches to public GitHub.

Files are UTF-8 quoted CSV with CRLF records.
- manifest.csv: Key,Value; SchemaVersion=1, PluginVersion, BatchID (UUID), SelectedCount, PreviewMaxEdge=1600, Mode=auto, ExportedCount, SkippedCount, OptionalMetadataErrors.
- metadata.csv: PhotoID,PhotoUUID,Filename,VirtualCopy,CaptureDate,Camera,Lens,FocalLength,Aperture,ShutterSpeed,ISO,FileType,Rating,Title,Caption,Latitude,Longitude,PreviewPath,Status. One row per selected record; EXPORTED or SKIPPED. Optional metadata may be blank; errors.csv distinguishes failed reads. GPS is capture location, not subject location.
- keywords.csv: KeywordPath,IncludeOnExport. Current allowed branches ~WHAT, ~ATTRIBUTE, ~PHOTOGRAPHY, ~CONTEXT, ~WHERE, ~REVIEW, excluding person-type subtrees, ~WHO, ~Pets, ~Relationship and legacy ~WHAT/~Occasion. Synonyms are not exported in schema 1. Review/context/location paths and titles/captions may contain private data.
- assignments.csv: PhotoID,KeywordPath; explicit assignments in exported hierarchy.
- errors.csv: PhotoID,Field,Error; optional read errors and skipped render reasons.
- previews/<PhotoID>.jpg: Lightroom-rendered JPEG, max 1600 pixels, sRGB, quality 0.8, no enlargement, no reimport. Embedded metadata minimisation and removal of face/GPS metadata requested via export settings; verify actual JPEG metadata during acceptance.
- COMPLETE.txt: completion marker; may include skipped records. Missing marker means incomplete, do not classify as complete.

Identity: PhotoID is catalogue-local; PhotoUUID persistent per SDK. Both must match when implementing import. Catalogue binding and retained batch snapshot/stale metadata validation required before any write-enabled importer. Never match by filename. No catalogue fingerprint yet.

Consumer validation: verify schema, marker, counts, unique IDs/UUIDs, assignment referential integrity, safe relative preview paths, existence and JPEG readability. Inspect every EXPORTED record; explicitly report SKIPPED. Do not treat failed optional reads as confirmed empty values. No protected metadata changes. Use actual hierarchy and approved vocabulary; legacy paths are not automatically new targets.

Acceptance: small selection of 5–10 stills including virtual copies, duplicate filenames, edited crop, GPS/no GPS, populated/empty title and caption, ratings and existing keywords. Verify selected count (including single selection), identity, rendered crop, metadata, privacy settings, preview dimensions, cancellation and skipped originals/video. Then test larger mixed batch and performance. Per-photo export sessions favour identity correctness over throughput; performance not measured. Optional shoot context currently supplied in accompanying chat, not manifest. No geocoder, result importer, human-review UI or automatic archive creation yet.
