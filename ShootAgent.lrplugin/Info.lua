return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 0.6.5.19",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Export Classification Batch", file = "ExportBatch.lua" },
        { title = "Import Classification Results", file = "ApplyResults.lua" },
        { title = "Open Review Queue", file = "ReviewQueue.lua" },
        { title = "Approve Shared Proposed Keyword", file = "ApproveKeyword.lua" },
        { title = "Decline Shared Proposed Keyword", file = "DeclineKeyword.lua" },
        { title = "Mark All Selected Reviews Resolved", file = "ResolveReview.lua" },
        { title = "Administration... (0.6.5.19)", file = "Administration.lua" },
    },
    VERSION = { major = 0, minor = 6, revision = 5, build = 19 },
}
