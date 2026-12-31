-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: main Hyprland configuration
--  Loaded only when the phone has no existing Hyprland config.
-- ─────────────────────────────────────────────────────────────────────────────

require("nandoroid/phone")
require("nandoroid/nandoroid")
require("nandoroid/gestures")
require("nandoroid/user_persistence")

-- Auto-rotate monitor and touch devices when orientation changes
hl.on("hyprland.start", function()
    hl.exec_cmd("iio-hyprland DSI-1")
end)
