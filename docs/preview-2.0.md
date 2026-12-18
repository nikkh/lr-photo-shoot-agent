# Shoot Agent 2.0 Preview 12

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

1. In Library Grid, select an unlabelled photograph and a yellow or green photograph. Open Library → Plug-in Extras → Process photographs. Choose Get editing advice and critique. Save to a private folder.
2. After OK, Finder selects the feedback ZIP. Upload just that ZIP in chat and ask for the feedback described in Instructions.txt. Local-index.csv beside it maps the numbered JPEGs to Lightroom names. The images themselves may be private. The ZIP includes rendered previews, labels and the instructions. It omits the local index and catalogue keyword hierarchy.
3. Select a handful of photos in Outstanding Issues and open Review decisions. Check whether the large preview, EXIF, title, keywords, ratings and question match as you click thumbnails. Previous and Next move within the group. Use the top list to switch groups. Close to end the session.
4. For one shared issue, try Mark group and uncheck an exception. This marks the entire group across pages. Choose the marked action to exclude unchecked photos. Check the count first. Use manual resolution only when the issue is already corrected. The command can change review records. Shared keyword approval may add a keyword. Cancelling a keyword confirmation returns to the same photo.
5. Open Shoot dashboard for the selected shoot. Portfolio dashboard summarises picked green stills by project and capture year. A photo in two projects counts once in the overall total. Rating percentages omit unassessed photos. A high rating does not confer portfolio membership.

## Scope

Feedback uses colour as a workflow hint, not a Develop history check. Unlabelled frames receive composition and cropping advice. Yellow and green frames receive critique. Red, rejected, blue, purple and video items are excluded from this route. Classification export and results import remain separate choices within Process photographs. Never import a feedback ZIP as classification results.

Photos with a single matching question can be reviewed together. Use Review individually for corrections or multiple questions. Marks last for the current session only. Administration retains the earlier review controls.

The dashboards are read-only summaries. Portfolio sequencing, curation states, crop overlays, saved critique history and an integrated AI service are outside this preview. No private correction plan ships in this build. Native layout and rendering require live testing in Lightroom Classic.
