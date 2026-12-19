return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent 2.0 Preview 27",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Process photographs...", file = "ProcessPhotos.lua" },
        { title = "Review decisions...", file = "VisualReview.lua" },
        { title = "Shoot dashboard...", file = "ShootDashboard.lua" },
        { title = "Portfolio dashboard...", file = "PortfolioDashboard.lua" },
        { title = "Administration...", file = "Administration.lua" },
    },
    VERSION = { major = 2, minor = 0, revision = 0, build = 27 },
}
