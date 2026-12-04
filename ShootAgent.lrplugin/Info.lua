return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent",
    LrLibraryMenuItems = {
        { title = "Export Metadata Audit (0.2.2)", file = "Audit.lua" },
        { title = "Validate Keyword Architecture (0.2.2)", file = "ValidateKeywords.lua" },
        { title = "Preview Keyword Migration (0.2.2)", file = "PreviewMigration.lua" },
        { title = "Create Missing Keywords (0.2.2)", file = "CreateKeywords.lua" },
        { title = "Apply Additive Keyword Migration (0.2.2)", file = "ApplyMigration.lua" },
    },
    VERSION = { major = 0, minor = 2, revision = 2, build = 7 },
}
