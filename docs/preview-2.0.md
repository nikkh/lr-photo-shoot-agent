# Shoot Agent 2.0 Preview 27

## Preview 27 release checks

- Open **Portfolio dashboard** and compare its loading time, overall totals, project and year scopes, and candidate lists. Loading reads Lightroom and AI ratings in batches and reuses them across scopes.
- Export yellow picks with GPS from a new location. The offline GeoNames scan still returns the nearest eligible place within 25 km as a candidate. Repeated coordinates can use the existing cache.
- In **Administration → Manage Collections**, open **Remove redundant workflow collection…**. The preview offers to remove the standard **07 - Classified - Review Required** smart collection when the standard **Review → Outstanding Issues** view is present. The review view covers every photo that the old workflow view showed. Lightroom applies the removal only after confirmation.
- Administration drops duplicate entries for review and photographic intent, test collections and completed one-off migration commands. Use **Review decisions** or **Shoot dashboard** for the everyday operations.

These changes have automated and simulated coverage. Confirm timing, collection removal and a complete new shoot on macOS before tagging the stable release.

## Set photographic intent

Select still photos in Grid, open **Shoot dashboard** and choose **Set photographic intent…** to apply a choice to that selection. In **Inspect photos**, the same button applies to the displayed photo and returns you to it.

- **Photographic work** is an image made for its own photographic qualities or for a body of work.
- **Personal snapshot** records a personal occasion or subject for your own use.
- **Reference photograph** records information you want to refer to later.
- **Undetermined** sets an explicit manual decision to leave the intent open.
- **Use AI intent** clears your manual override. The current AI intent applies if available. A manual choice takes precedence during reclassification.

The **Photographic Library** intent collections use the effective intent. If those views are missing, open **Administration → Manage Collections → Create or repair Photographic Library**.

## Simplify the Collections panel

Open **Administration → Manage Collections → Preview a simpler Collections panel**. Read the proposed tree and choose **Move listed collections** if it suits you.

- **Review** keeps **Outstanding Issues** at the top level. The three standard filters for identification, metadata conflicts and proposed keywords move into **Issue types**.
- **AI Ratings** keeps **Four stars and above** and any other existing summaries at the top level. The five individual rating bands move into **Individual star ratings**.

Collapse those two sets to shorten the everyday list. Recognised smart collections move with their original identity, rules and membership. Custom rules or name conflicts appear in the preview for manual review. Workflow, batch history, projects and catalogue health stay where they are. Run the preview again to confirm the resulting tree.

Native Lightroom confirmation is pending. Automated tests cover cancellation, stale plans, moving standard views, retaining custom rules, auditing the nested paths and running the tidy-up again.

## Tidy smart collections

Use **Administration → Manage Collections → Tidy Workflow and AI Ratings**. Review the list before applying it. The command updates recognised standard rules in place, adds missing standard views and lists custom rules or conflicting names for manual review. Personal and custom collections remain where they are.

The standard **Awaiting Classification** view now uses yellow picks, **Ready for Use** uses green picks, and the AI star views use picked green photos. These views exclude videos. Follow-up decisions still have their own views. Historical batches, projects and catalogue-health queues remain available.

Native Lightroom confirmation of the intent controls and collection migration is pending. Automated tests cover manual overrides, clearing an override, selection scope, custom collection rules, changes after confirmation and repeated tidy-up runs.

## Inspect a photograph and open portfolio candidates

Preview 23 also fixes a Preview 22 display issue where Previous and Next could update the title while leaving the previous image and details in place.

- In Lightroom Grid, select one photo or a group. Open **Library → Plug-in Extras → Shoot dashboard**, then choose **Inspect photos**. The inspector starts on the active Lightroom photo if it is a still. Use **Previous** and **Next** to work through the selected stills.
- The large preview sits alongside Lightroom and AI ratings, the AI score and its five criteria, the assessment rationale, editing guidance and photo metadata. The details pane scrolls when needed. Photos without an assessment can still be inspected.
- Open **Portfolio dashboard**, choose an existing project and click **Open … candidates**. The list contains that project's picked green photos with four or five stars from either Lightroom or the AI. The same control works on the overall and year views. The inspector uses the chosen list without changing the Grid selection.
- Portfolio candidates are a shortlist for your judgement of how a photo contributes to the project.

Native Lightroom acceptance of the inspector and portfolio actions is pending. The SDK-mock suite covers navigation, unassessed photos, selection scope and projects with and without candidates.

## Shoot dashboard

Preview 26 counts a picked still with a grey Lightroom colour and unavailable label text as **Picked · To develop**. Readable custom labels remain in **Other labels or flags**. This uses Lightroom’s existing flags and labels.

Preview 25 shows Lightroom's Pick, Unflagged and Reject totals separately from workflow stages. For a picked still with no label text, the dashboard uses **Picked · To develop** when Lightroom reports an ambiguous colour. Custom label text keeps the photo in **Other labels or flags**. Open that count to see the flag and label combinations and select the photos in Grid if desired.

Preview 21 opens Lightroom Map directly from **Show … without GPS**, after selecting the matching yellow picks. Other dashboard counts open in Grid.

Preview 20 fixes the five rating rows, the missing-GPS button and the optional video count. Lightroom takes the child controls when the container is created, so this build prepares those controls before creating their containers.

1. In Lightroom Grid, select a whole shoot or any subset. Open **Library → Plug-in Extras → Shoot dashboard**. The dashboard uses the exact selection from when it opens.
2. The progress counts distinguish unflagged photos, picks to develop, yellow picks ready to classify, green picks ready to use, rejected photos and other labels or flags. Videos appear separately when present. Click a count to select that group in Grid. Reopen the dashboard with a new selection to work on a different part of the shoot.
3. **Show … without GPS** selects only yellow picks without coordinates and opens Map. Add their location while you remember it. To export all the intended yellow picks afterwards, reselect the shoot and reopen the dashboard. You can also export the yellow picks as they are.
4. **Export … for classification** sends the selected yellow picks to the existing batch exporter. **Import results** opens the existing importer and requires all photos in the chosen batch to be within the captured selection. The regular **Process photographs** importer remains available for batches from elsewhere in the catalogue.
5. Open **Follow-up decisions** to review outstanding questions in the captured selection. Green picks still count as ready to use. Rating comparisons are limited to picked green photos with both ratings, and portfolio candidates are picked green photos with at least four stars from either rating.

## Classification and review

Import accepts rounding to six decimal places on either GPS coordinate. Larger changes or added or missing coordinates stop the import and show the filename and both readings. Classification leaves GPS untouched.

For a species replacement, **Keep** immediately dismisses that suggestion and retains the current keyword. **Replace with…** previews the proposed change. **Specify different species…** searches the same keyword branch. To add a missing species, type its full name and select Add in the list. Check the keyword and photo count before choosing Replace. Other review issues stay open.

Location confirmation shows the keyword path from country to place. Selecting **United Kingdom › Scotland › Aviemore** fills Country with United Kingdom, State / Province with Scotland and City / Locality with Aviemore. Wales and Northern Ireland follow the same pattern. English county paths keep the county as State / Province. Editing the Lightroom fields leaves the selected keyword path intact. Installing this version leaves previous decisions unchanged.

Only eligible yellow photos advance to green. Unlabelled photos keep their current label and receive composition advice. Blue, purple, custom and rejected photos keep their labels and any existing guidance. For Preview 13 and 14 exports that grouped unlabelled photos with other labels, the importer checks the live photo before applying any supplied crop advice.

Find **Editing guidance** under **AI Cleanliness / 10** in the Photo Shoot Agent Metadata panel. The field now uses the same editable text format as the assessment rationale. Reclassification replaces any manual edits to guidance. For photos in **Review decisions**, click **Show details** to read the full suggestion. Previously imported guidance is already available.

When one photo has a clear location replacement, **Use** shows the proposed change for you to check before choosing **Apply**. **Keep** immediately closes the warning and retains the existing location. **Specify different location…** lets you choose another place. All three preserve GPS. Skip photo leaves the question open.

Review decisions now asks a short question. Choose Show details to see the original warning and any recorded location evidence. The review shows assigned place keywords and any separate Lightroom location. An earlier GPS suggestion is a clue from the saved review, not a live map lookup. Keep current location closes the warning without editing the location. Different questions stay in separate groups.

Each action has its own heading. Choose This photo, Marked (with the current count) or All photos beneath it. A single photo has one button per action. **All includes unmarked photos.** For a confirmed location estimate with only one warning, Confirm location immediately clears that warning and leaves GPS and keywords unchanged. Open in Lightroom selects the current photo for manual correction and ends the session. Keyword approvals and declines still ask for confirmation.

After a decision the next outstanding question opens automatically. The window may redraw between decisions. Skip photo leaves that photo open for another session. Close ends this session and keeps completed decisions.

Click the thumbnail image or its number to view that photo. Use the separate checkbox to mark it for a batch decision. Previous and Next switch photos in the open window. Switching groups or crossing a 50-photo boundary rebuilds the window to limit memory use. The filename, large image and arrow beneath the thumbnail should always agree. Check this before continuing.

This macOS preview uses the existing catalogue metadata and plug-in identifier. Keep the previous installation in its own folder. Back up the catalogue, disable the old copy in Lightroom Classic Plug-in Manager and add the extracted ShootAgent.lrplugin. Enable only one copy at a time. To return to the earlier build, disable this one and re-enable the old copy. Switching versions does not undo decisions.

## Choose a different location

1. Under **Specify different location…**, choose **This photo**, **Marked** or **All photos**. All includes every photo in the current group, including other thumbnail pages. On a single photo, click the location button directly.
2. Type a place name or part of it. The list searches your current Lightroom location keywords. Add a county or country to narrow the results. Exact place names appear above places within them. A unique exact match or a single result is selected automatically. Check the choice before applying.
3. For a missing place, search for and select its parent. Tick **Add a new place under the selected location** and enter just the new name.
4. Check which keyword will be removed from the photo. The picker preselects a directly assigned flagged location or the sole shared location in a group. If current location keywords differ, mark a matching subset.
5. Choose **Review change**. Check the proposed keyword and all four Lightroom location fields. Blank fields will be cleared. **Apply** sets the displayed fields on every targeted photo and closes the matching question. The group shares one recovery journal. Existing GPS pins stay unchanged and may still indicate the previous place. Cancel returns to the review.

## First five minutes

1. Select new or previously classified photos together in Grid. Choose **Library → Plug-in Extras → Process photographs → Classify or reclassify selected photos**. Save the batch to a private folder. After OK, Finder selects the ZIP. It includes previews, metadata, keywords and available GPS.
2. Send that ZIP for full classification. Use **Process photographs → Import classification results** to check and apply the returned results. Find **Editing guidance** in the **Photo Shoot Agent** view of the Metadata panel. Re-export after editing to get fresh recommendations based on the current preview.
3. Select a handful of photos in Outstanding Issues and open Review decisions. Check whether the large preview, EXIF, title, keywords, ratings and question match as you click thumbnails. Previous and Next move within the group. Use the top list to switch groups. Close to end the session.
4. For one shared issue, try Mark group and uncheck an exception. This marks the entire group across pages. Choose the marked action to exclude unchecked photos. Check the count first. Use manual resolution only when the issue is already corrected. The command can change review records. Shared keyword approval may add a keyword. Cancelling a keyword confirmation returns to the same photo.
5. Open Shoot dashboard for the current selection. Portfolio dashboard summarises picked green stills by project and capture year. A photo in two projects counts once in the overall total. Rating percentages omit unassessed photos. A high rating does not confer portfolio membership.

## Scope

Each new classification includes one short suggestion for eligible photos. Unlabelled photos receive composition or cropping advice and stay unlabelled. Yellow and green photos receive a suggestion for refining the current edit. Eligible yellow photos still turn green on import. Guidance leaves Develop settings and Lightroom stars alone. Older batches can still be imported without supplying guidance.

For new batches, follow the manifest’s AssessmentResultHeader and EditingGuidancePolicy. Append EditingGuidance to result-assessments.csv using GuidanceStage from metadata.csv. No separate feedback file is needed.

Photos with a single matching question can be reviewed together. Use Review individually for corrections or multiple questions. Marks last for the current session only.

The Portfolio dashboard and photo inspector are read-only. Portfolio sequencing, curation states, crop overlays, saved critique history and an integrated AI service are outside this preview. No private correction plan ships in this build. Native layout and rendering require live testing in Lightroom Classic.
