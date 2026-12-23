# Photo Shoot Agent 2.1 Preview 6

## Finish catalogue work from a selection

- **Administration → Recheck Selected Photos** recalculates saved quality indicators for the selected stills after manual edits. It reports cleared flags and remaining missing location, genre or geographic conflicts. If the selection has open decisions, it offers to open them. It leaves image metadata untouched.
- In **06 - Catalogue Health → Missing Location**, select picked green photos from the same known place. Use **Administration → Set Location for Selected Photos…**. Search for the place or add it beneath an existing keyword, then check the full path and photo count before applying. The command assigns the location keyword and fills compatible blank location fields. It leaves GPS coordinates and existing location fields as recorded.
- In **Geographic Conflicts**, select photos and open **Review decisions**. Existing decisions are presented first. For a selection without an open decision, the conflict review shows the incompatible location paths for a matching group. Choose the correct place to keep or assign. The confirmation lists the other location keywords that will be removed. GPS and independent review decisions stay as recorded.
- In **Missing Genre**, assign a catalogue genre keyword in Lightroom. The smart collection updates from the keywords.

## Simplify the Collections panel

Use **Administration → Manage Collections → Preview a simpler Collections panel**. Review the proposed moves and choose **Move listed collections**. Standard historical GPS, keyword and identification views can move to **06 - Catalogue Health → Diagnostics**. Missing Location, Missing Genre and Geographic Conflicts stay visible. Custom rules stay where they are. The moves retain collection IDs, rules and membership. Collection validation and upgrades recognise the nested views.

## Import batches with unrated photos

Older exports may store an unrated photograph as blank while Lightroom reads it as zero stars. Both representations now pass import preflight. Actual star, title and caption changes still stop import and the message names the photo and changed fields. Retry an unapplied results ZIP from its original batch folder if that was the only discrepancy.

## Shoot dashboard for review after classification

Once the selection has ready photos and no open workflow stages, the Shoot dashboard puts five-star photos and rating disagreements first. AI and Lightroom five-star counts include independently rated ready photos. Comparison rows use photos with both ratings. Counts open the matching photographs in the inspector. The dashboard offers a 4- or 5-star group when it narrows the ready selection.

During processing, the dashboard shows the populated workflow stages and the available actions. Outstanding decisions are accessible directly. Export appears when selected yellow picks are ready to classify, and import stays available.

## Identify a plant in review

A plant review asks **Which plant is shown?** and explains what to look at. This can be the tree a bird is perched in, the plant it is eating from, or a plant photographed in its own right. Existing Waxwing berry questions open in the same screen.

Choose **Choose plant…** for **This photo**, **Marked**, or the whole matching review group. Search for an existing plant keyword. To create one, select its parent, enable **Add a new plant under the selected keyword**, and enter the name. Review the keyword path and photo count before assigning it. Choose **Leave plant unidentified** to close a single question with the existing keywords, or **Skip photo** to come back later.

The assignment adds one plant keyword and closes only that question. Other keywords and decisions stay as they were. New exports include the plant-review convention under `PlantReviewPolicy`.

## AI five-star trend

Open **Portfolio dashboard → AI five-star trend…** to compare the share of AI five-star photos by capture year. Each row shows the percentage and the five-star count out of all AI-assessed photos that year.

The chart covers picked green stills across the catalogue. Unassessed and undated photos do not enter the percentages. A year with dated eligible photos and no AI ratings displays a dash. A rated year with no five-star photos displays 0.0%. The chart uses a shared scale from zero, shown above the bars.

This is the five-star share of the currently eligible catalogue. Years can have different numbers of assessed photos, and the current year may be incomplete. The chart uses the existing dashboard scan.

## Install the preview on macOS

1. Back up the Lightroom Classic catalogue and retain the 2.0.0 plug-in folder.
2. Extract the installation ZIP. In **File → Plug-in Manager**, disable the previous Photo Shoot Agent instance and add the extracted `ShootAgent.lrplugin` folder. Check that **Photo Shoot Agent 2.1 Preview 6** appears.
3. Retry an unapplied unrated-photo batch. Check the Lightroom star ratings after import.
4. In **Missing Location**, assign the same known place to a small selection and check that the photos leave the collection. Correct GPS manually on another photo and run **Recheck Selected Photos**.
5. Preview the collection moves, apply them if the layout suits you, and check that **Diagnostics** and any personal collections appear as expected.

To return to 2.0.0, disable the preview and re-enable 2.0.0.
