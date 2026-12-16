return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 1.1.0",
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
        { title = "Administration... (1.1.0)", file = "Administration.lua" },
    },
    VERSION = { major = 1, minor = 1, revision = 0, build = 0 },
}
