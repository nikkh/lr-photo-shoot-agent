return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent",
    LrLibraryMenuItems = {
        { title = "Export Metadata Audit (0.3.0.8)", file = "Audit.lua" },
        { title = "Validate Keyword Architecture (0.3.0.8)", file = "ValidateKeywords.lua" },
        { title = "Preview Keyword Migration (0.3.0.8)", file = "PreviewMigration.lua" },
        { title = "Create Missing Keywords (0.3.0.8)", file = "CreateKeywords.lua" },
        { title = "Apply Additive Keyword Migration (0.3.0.8)", file = "ApplyMigration.lua" },
        { title = "Export Classification Batch (0.3.0.8)", file = "ExportBatch.lua" },
    },
    VERSION = { major = 0, minor = 3, revision = 0, build = 8 },
}
