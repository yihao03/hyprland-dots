--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- and https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/

hl.workspace_rule({
	workspace = "s[true]",
	layout = "dwindle",
})

hl.window_rule({
	-- Fix some dragging issues with XWayland
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},
	no_focus = true,
})

hl.layer_rule({
	name = "noctalia",
	match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd)$" },
	ignore_alpha = 0.5,
	blur = true,
	blur_popups = true,
})

hl.layer_rule({
	name = "hide-notifications",
	match = { namespace = "noctalia-notification$" },
	no_screen_share = true,
})

hl.window_rule({
	match = { initial_title = "Noctalia Settings" },
	no_screen_share = true,
})

hl.window_rule({
	match = { class = "eu.mozilla.Thunderbird", initial_title = "negative:.*Thunderbird|Write.*" },
	float = true,
})

hl.window_rule({
	match = { title = "Picture-in-Picture" },
	float = true,
	size = { "(monitor_w*0.3)", "(monitor_h*0.3)" },
})

hl.window_rule({
	match = { initial_class = "com.mitchellh.ghostty" },
})

hl.window_rule({
	match = {
		class = "org.telegram.desktop",
		title = "Media viewer",
	},
	float = true,
	fullscreen = true,
})

hl.window_rule({
	match = { class = "org.telegram.desktop", title = "Choose Files" },
	float = true,
})

hl.window_rule({
	match = { initial_class = "^brave-web[.]whatsapp[.]com__-Default$" },
	workspace = "special:magic",
})

-- zoom
hl.window_rule({
	match = { class = "Zoom", initial_title = "negative:Zoom Workplace|Zoom Workplace - .*|Meeting" },
	float = true,
})

hl.window_rule({
	match = { class = "Zoom", initial_title = "Meeting" },
	suppress_event = "activate activatefocus",
})

hl.window_rule({
	match = { title = "as_toolbar" },
	opacity = 0.5,
})

-- libreoffice
hl.window_rule({
	match = { class = "libreoffice-.*" },
	suppress_event = "maximize",
})

hl.window_rule({
	match = { class = "libreoffice-impress", title = "Console:.*" },
	suppress_event = "activate activatefocus",
})

hl.window_rule({
	match = { class = "libreoffice-impress", title = "Presenting: .*" },
	scrolling_width = 0.75,
	fullscreen_state = "0 3",
})

hl.window_rule({
	match = { class = "granola", title = "Nub" },
	move = { "(monitor_w * 0.95)", "30" },
	pin = true,
	decorate = false,
	no_blur = true,
	no_initial_focus = true,
	suppress_event = "activate activatefocus",
})

hl.window_rule({
	match = { class = "org.gnome.Nautilus|dev.noctalia.Noctalia|xdg-desktop-portal-gtk" },
	float = true,
	rounding = 18,
	rounding_power = 3.5,
	size = { "(monitor_w * 0.7)", "(monitor_h * 0.7)" },
})

hl.window_rule({
	match = { title = "Celluloid" },
	suppress_event = "maximize",
})

hl.window_rule({
	match = {
		initial_class = "GTK Application",
		initial_title = "SunshineTablet",
	},
	float = true,
})
