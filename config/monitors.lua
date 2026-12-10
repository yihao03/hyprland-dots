------------------
---- MONITORS ----
------------------

local constants = require("config.constants")
local main_mod = constants.main_mod
local noct_prefix = constants.noct_prefix
local timeout = constants.timeout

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
hl.monitor({
	output = BUILT_IN_OUTPUT,
	mode = "preferred",
	position = "auto",
	scale = "1.5",
	icc = "/home/yihao/.local/share/icc/default.icm",
	-- cm = "hdr",
})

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

local function notify_no_external_monitor()
	hl.notification.create({ text = "No external monitor detected", timeout = timeout.medium })
end

hl.bind("switch:on:Lid Switch", function()
	if not is_lid_closed() then return end
	if not has_external_monitor() then
		hl.dispatch(hl.dsp.exec_cmd(noct_prefix .. " session lock-and-suspend"))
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

local function mirror_screen()
	local monitors = hl.get_monitors()
	if #monitors == 1 then
		notify_no_external_monitor()
		return
	end

	local window = hl.get_window("class:at.yrlf.wl_mirror")
	if window then
		hl.notification.create({ text = "Stopping screen mirroring", timeout = timeout.medium })
		hl.exec_cmd("pkill -9 wl-mirror")
	else
		for _, monitor in ipairs(monitors) do
			if monitor.name ~= BUILT_IN_OUTPUT then
				hl.notification.create({
					text = "Starting screen mirroring on " .. monitor.description,
					timeout = timeout.medium,
				})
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
	{ key = "M", desc = "Toggle mirroring", fn = mirror_screen },
}

hl.bind(main_mod .. " + P", function()
	local parts = {}
	for i, b in ipairs(display_binds) do
		parts[i] = b.key .. ": " .. b.desc
	end
	hl.notification.create({
		text = table.concat(parts, ", "),
		timeout = timeout.medium,
	})
	hl.dispatch(hl.dsp.submap("displayControl"))
end)

hl.define_submap("displayControl", "reset", function()
	for _, b in ipairs(display_binds) do
		hl.bind(b.key, b.fn)
	end

	hl.bind(
		"catchall",
		function() hl.notification.create({ text = "Escaping display control", timeout = timeout.medium }) end
	)
end)

hl.on("monitor.removed", function(monitor)
	-- Panel disable events are not external unplugs, regardless of event order.
	if monitor.name == BUILT_IN_OUTPUT then return end

	if not is_lid_closed() then
		hl.monitor({ output = BUILT_IN_OUTPUT, disabled = false })
		hl.dispatch(hl.dsp.reload_config())
	elseif not has_external_monitor(monitor.name) then
		hl.dispatch(hl.dsp.exec_cmd(noct_prefix .. " session lock-and-suspend"))
	end
end)
