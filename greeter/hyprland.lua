-- Hyprland for the greetd login screen (started by start.sh): no binds, only the greeter.
-- same as ~/.config/hypr/hyprland/general.lua; without it Hyprland picks its own (bigger) scale
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.config({
    input = {
        kb_layout = "us",
        numlock_by_default = true,
        touchpad = { natural_scroll = true, clickfinger_behavior = true },
    },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("'" .. os.getenv("END4_GREETER_DIR") .. "/start.sh' shell")
end)
