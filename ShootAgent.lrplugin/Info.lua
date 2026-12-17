return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 1.3.1 RC2",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Botanical Identification for Selected Photos...", file = "BotanicalReview.lua" },
        { title = "Export Classification Batch", file = "ExportBatch.lua" },
        { title = "Import Classification Results", file = "ApplyResults.lua" },
        { title = "Open Review Queue", file = "ReviewQueue.lua" },
        { title = "Resolve Review Issues...", file = "ReviewActions.lua" },
        { title = "Set Photographic Intent...", file = "SetIntent.lua" },
        { title = "Apply AI Ratings", file = "ApplyAIRatings.lua" },
        { title = "Refresh Selected Photo Quality", file = "RefreshQualitySelection.lua" },
        { title = "Acknowledge Photographic Opportunities", file = "AcknowledgeOpportunity.lua" },
        { title = "Catalogue Maintenance...", file = "CatalogueMaintenance.lua" },
        { title = "Manage Collections...", file = "ManageCollections.lua" },
        { title = "Administration... (1.3.1 RC2)", file = "Administration.lua" },
    },
    VERSION = { major = 1, minor = 3, revision = 1, build = 2 },
}

