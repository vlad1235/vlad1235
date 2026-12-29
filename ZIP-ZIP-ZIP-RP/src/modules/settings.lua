-- Settings defaults and persistence adapter.
local Settings = {}

Settings.Defaults = {
    Theme = "Purple",
    Accent = "Violet",
    Minimized = false,
}

function Settings.Init(_context)
    -- TODO: Add validated configuration load/save.
    return Settings
end

return Settings
