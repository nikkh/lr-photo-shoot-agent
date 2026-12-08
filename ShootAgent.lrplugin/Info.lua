return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 0.10.0.56",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Export Classification Batch", file = "ExportBatch.lua" },
        { title = "Import Classification Results", file = "ApplyResults.lua" },
        { title = "Open Review Queue", file = "ReviewQueue.lua" },
        { title = "Resolve Review Issues...", file = "ReviewActions.lua" },
        { title = "Set Photographic Intent...", file = "SetIntent.lua" },
        { title = "Apply AI Ratings", file = "ApplyAIRatings.lua" },
        { title = "Manage Collections...", file = "ManageCollections.lua" },
        { title = "Administration... (0.10.0.56)", file = "Administration.lua" },
    },
    VERSION = { major = 0, minor = 10, revision = 0, build = 56 },
}
