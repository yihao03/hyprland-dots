------------------
---- MONITORS ----
------------------

local constants = require("config.constants")
local utils = require("config.utils")
local main_mod = constants.main_mod

local BUILT_IN_OUTPUT = "eDP-1"

hl.monitor({
	output = "TABLET-1",
	mode = "2360x1640@60",
	scale = 1.6,
})

hl.monitor({
	output = "desc:Acer Technologies EK221Q H 1335088483W01",
	mode = "1920x1080@100",
	position = "auto-center-right",
})

hl.monitor({
	output = "desc:Beihai Century Joint Innovation Technology Co.Ltd X240 0000000000000",
	mode = "1920x1080@120",
	position = "auto-center-left",
	cm = "auto",
})

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
local function configure_panel(output, cm, icc)
	hl.monitor({
		output = output,
		mode = "preferred",
		position = "auto",
		scale = "1.5",
		bitdepth = 10,
		cm = cm,
		icc = icc,
	})
end

local function enable_panel_sdr()
	configure_panel(BUILT_IN_OUTPUT, "srgb", "/home/yihao/.local/share/icc/default.icm")
end

enable_panel_sdr()

----------------------------
---- DISPLAY SHORTCUTS  ----
----------------------------
local function is_lid_closed()
	-- Switch events can be missed across suspend; Lua state also resets on reload.
	-- Read the kernel state for each decision instead of caching switch events.
	local pipe = io.popen("cat /proc/acpi/button/lid/*/state 2>/dev/null", "r")
	if not pipe then return false end
	local state = pipe:read("*a") or ""
	pipe:close()
	return state:match("state:%s*closed") ~= nil
end

local function has_external_monitor(excluded_output)
	for _, monitor in ipairs(hl.get_monitors()) do
		if monitor.name ~= BUILT_IN_OUTPUT and monitor.name ~= excluded_output then return true end
	end
	return false
end

local function notify_no_external_monitor() utils.show_osd("No external monitor detected", "device-desktop-question") end

hl.bind("switch:on:Lid Switch", function()
	if not is_lid_closed() then return end
	if not has_external_monitor() then
		hl.dispatch(hl.dsp.exec_cmd(constants.noct_prefix .. " session lock-and-suspend"))
	else
		hl.monitor({ output = BUILT_IN_OUTPUT, disabled = true })
	end
end, { locked = true, submap_universal = true, ignore_mods = true })

hl.bind("switch:off:Lid Switch", function()
	hl.monitor({ output = BUILT_IN_OUTPUT, disabled = false })
	hl.dispatch(hl.dsp.reload_config())
end, { locked = true, submap_universal = true, ignore_mods = true })

local function toggle_built_in_display()
	if not has_external_monitor() then
		notify_no_external_monitor()
		return
	end

	if is_lid_closed() then return end

	local built_in = hl.get_monitor(BUILT_IN_OUTPUT)
	hl.monitor({ output = BUILT_IN_OUTPUT, disabled = built_in ~= nil and built_in.enabled })
end

local function toggle_hdr()
	local panel = hl.get_monitor(BUILT_IN_OUTPUT)
	if not panel or not panel.enabled or panel.description == "" or is_lid_closed() then
		utils.show_osd("Built-in display unavailable")
		return
	end

	-- Hyprland merges by selector and uses the last matching rule. A separate
	-- description selector keeps HDR from inheriting the eDP-1 ICC profile.
	if panel.cm == "hdr" or panel.cm == "hdredid" then
		enable_panel_sdr()
		utils.show_osd("Switching to SDR")
	else
		configure_panel("desc:" .. panel.description, "hdr")
		utils.show_osd("Switching to HDR")
	end
end

local function mirror_screen()
	local monitors = hl.get_monitors()
	if #monitors == 1 then
		notify_no_external_monitor()
		return
	end

	local window = hl.get_window("class:at.yrlf.wl_mirror")
	if window then
		utils.show_osd("Stopping screen mirroring", "device-desktop-check")
		hl.exec_cmd("pkill -9 wl-mirror")
	else
		for _, monitor in ipairs(monitors) do
			if monitor.name ~= BUILT_IN_OUTPUT then
				utils.show_osd("Starting screen mirroring on " .. monitor.description, "device-desktop-check")
				hl.exec_cmd("wl-mirror " .. BUILT_IN_OUTPUT, { monitor = monitor.name, fullscreen = true })
			end
		end

		-- Focus the built in display after a short delay to prevent the spawned wl-mirror
		-- window from stealing focus
		hl.timer(
			function() hl.dispatch(hl.dsp.focus({ monitor = BUILT_IN_OUTPUT })) end,
			{ timeout = 50, type = "oneshot" }
		)
	end
end

local display_binds = {
	{ key = "T", desc = "Toggle built-in display", fn = toggle_built_in_display },
	{ key = "H", desc = "Toggle built-in HDR", fn = toggle_hdr },
	{ key = "M", desc = "Toggle mirroring", fn = mirror_screen },
}

hl.bind(main_mod .. " + P", function()
	local parts = {}
	for i, b in ipairs(display_binds) do
		parts[i] = b.key .. ": " .. b.desc
	end
	utils.show_notification("Display control: ", table.concat(parts, "\n"))
	hl.dispatch(hl.dsp.submap("displayControl"))
end)

hl.define_submap("displayControl", "reset", function()
	for _, b in ipairs(display_binds) do
		hl.bind(b.key, b.fn)
	end

	hl.bind("catchall", function() utils.show_osd("Escaped display control") end)
end)

hl.on("monitor.removed", function(monitor)
	-- Panel disable events are not external unplugs, regardless of event order.
	if monitor.name == BUILT_IN_OUTPUT then return end

	if not is_lid_closed() then
		hl.monitor({ output = BUILT_IN_OUTPUT, disabled = false })
		hl.dispatch(hl.dsp.reload_config())
	elseif not has_external_monitor(monitor.name) then
		hl.dispatch(hl.dsp.exec_cmd(constants.noct_prefix .. " session lock-and-suspend"))
	end
end)
