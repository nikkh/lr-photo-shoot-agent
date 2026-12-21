# Photo Shoot Agent 2.1 Preview 5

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
2. Extract the installation ZIP. In **File → Plug-in Manager**, disable the previous Photo Shoot Agent instance and add the extracted `ShootAgent.lrplugin` folder. Check that **Photo Shoot Agent 2.1 Preview 5** appears.
3. Open **Shoot dashboard** on a completed shoot and inspect a five-star count. Then test a shoot with yellow photos to check the classification actions.

To return to 2.0.0, disable the preview and re-enable 2.0.0.
