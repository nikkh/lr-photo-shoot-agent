# Photo Shoot Agent 2.0.0

## Install or upgrade on macOS

1. Back up your Lightroom Classic catalogue. Keep your previous plug-in folder and any completed batch folders.
2. Unzip the installation package to a permanent folder.
3. Open **File → Plug-in Manager**. Disable the previous Photo Shoot Agent instance, choose **Add**, then select the extracted `ShootAgent.lrplugin` folder.
4. Check for **Photo Shoot Agent 2.0.0** in Plug-in Manager. In Grid, select a few photos and open **Library → Plug-in Extras → Shoot dashboard**. Confirm the selection count matches.

The plug-in keeps its catalogue identifier, so the existing Photo Shoot Agent metadata is available after the upgrade. To return to the previous plug-in, disable 2.0.0 and re-enable the earlier copy. Catalogue changes already applied remain in effect.

## Process a shoot

1. Import in Lightroom Classic, cull and flag picks. Edit the picks and give them a yellow label when ready for classification.
2. Select the shoot or sub-shoot and open **Shoot dashboard**. Use the missing-GPS action to open Map with those photos selected if you want to add coordinates.
3. Export the batch and send the ZIP privately for classification. Import the results ZIP using **Process photographs** or **Shoot dashboard**. Eligible yellow photos advance to green. Lightroom stars and Develop settings stay as they were.
4. Use **Review decisions** for proposed corrections. In **Inspect photos**, see each photo's metadata, assessment and editing guidance. Use **Set photographic intent** in the dashboard for the selection, or in the inspector for the displayed photo.

## Portfolio and smart collections

- **Portfolio dashboard** offers catalogue, project and year views. Candidates are picked green stills with four or five stars in either Lightroom or the independent AI assessment.
- **Administration → Manage Collections → Preview a simpler Collections panel** groups recognised detailed views under collapsible sets.
- **Remove redundant workflow collection** shows the proposed removal and asks for confirmation. It requires the standard **Review → Outstanding Issues** collection.
- To restore a deleted **Outstanding Issues** view, select a photo with no open decisions. Choose **Review decisions → Open queue → Create**.

The catalogue owner accepted Preview 27 in Lightroom Classic. This stable package carries forward those features. The release build also has an automated regression check for importing a stable-version export alongside older preview formats.
