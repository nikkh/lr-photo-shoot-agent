return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 0.7.0.21",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Export Classification Batch", file = "ExportBatch.lua" },
        { title = "Import Classification Results", file = "ApplyResults.lua" },
        { title = "Open Review Queue", file = "ReviewQueue.lua" },
        { title = "Approve Shared Proposed Keyword", file = "ApproveKeyword.lua" },
        { title = "Decline Shared Proposed Keyword", file = "DeclineKeyword.lua" },
        { title = "Mark All Selected Reviews Resolved", file = "ResolveReview.lua" },
        { title = "Administration... (0.7.0.21)", file = "Administration.lua" },
    },
    VERSION = { major = 0, minor = 7, revision = 0, build = 21 },
}
