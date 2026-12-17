# Photo Shoot Agent 1.4.1

Keep a catalogue backup and the previous plug-in. Extract separately. Disable the old copy in Lightroom Classic Plug-in Manager and add ShootAgent.lrplugin. The metadata schema is unchanged.

Run Library → Plug-in Extras → Export Geographic Evidence… once. Choose a private directory. Finder reveals GeographicEvidence-*.csv. No selection or maintenance is needed. This command reads all catalogue stills, including rejected photos, to check repeated coordinates across shoots. It writes one local CSV and makes no catalogue changes. The file contains precise locations, potentially including home, filenames, titles, captions, review information and timestamps. Share privately. No previews are included.

## Using the report

Filter Ready to Yes for picked green stills. Missing and invalid GPS are distinguished. CoordinatesLatLon is latitude followed by longitude rounded to six decimals. CoordinatePhotos counts records, including virtual copies. CoordinateLocations counts distinct unambiguous deepest location paths. Matching coordinates across paths are leads for investigation and can be legitimate, for example Home and My Studio.

PreviousPhotoID and NextPhotoID link to candidate GPS evidence within 30 minutes, the same deepest path, recorded day and time zone suffix. Seconds are whole seconds. Ties use catalogue ID. Missing or unsupported timestamps cannot anchor a sequence. Camera clocks can disagree. Candidates require picked green stills, existing GPS, no active review and no detected cross-location reuse, conflicting paths or matching plugin-marked approximate coordinate. Candidate status cannot establish accuracy. Check titles, subjects, shooting sequence and distances before proposing attraction clusters. Do not assign a single city coordinate by default.

LocationReviewEvidence compares open geographic proposals with current keyword paths. More specific assignments can explain older review messages. The report neither closes issues nor validates native location fields. No geographic reference is created.

Run texlua tests/evidence141.lua from the release root for a simulated export and cancellation test. Live Lightroom verification is pending.
