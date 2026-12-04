return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 6.0,
    LrToolkitIdentifier = "com.nikkh.lr-photo-shoot-agent",
    LrPluginName = "Photo Shoot Agent",
    LrMetadataProvider = "ReviewMetadata.lua",
    LrMetadataTagsetFactory = "ReviewTagset.lua",
    LrLibraryMenuItems = {
        { title = "Export Metadata Audit (0.4.0.9)", file = "Audit.lua" },
        { title = "Validate Keyword Architecture (0.4.0.9)", file = "ValidateKeywords.lua" },
        { title = "Preview Keyword Migration (0.4.0.9)", file = "PreviewMigration.lua" },
        { title = "Create Missing Keywords (0.4.0.9)", file = "CreateKeywords.lua" },
        { title = "Apply Additive Keyword Migration (0.4.0.9)", file = "ApplyMigration.lua" },
        { title = "Export Classification Batch (0.4.0.9)", file = "ExportBatch.lua" },
        { title = "Validate Classification Results (0.4.0.9)", file = "ValidateResults.lua" },
        { title = "Apply Classification Results (0.4.0.9)", file = "ApplyResults.lua" },
    },
    VERSION = { major = 0, minor = 4, revision = 0, build = 9 },
}
