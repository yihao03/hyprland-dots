local M = {}

-- Launch apps in their own systemd scopes within the UWSM session.
function M.scoped_cmd(cmd) return "runapp " .. cmd end

function M.launch_app(cmd) return hl.dsp.exec_cmd(M.scoped_cmd(cmd)) end

M.lt = function(a, b) return a < b end
M.gt = function(a, b) return a > b end

local timeout = require("config.constants").timeout

local function get_active_tiled_workspace() return hl.get_active_special_workspace() or hl.get_active_workspace() end

-- Select an action at keypress time so each workspace can use its own layout.
function M.layout_binding(actions)
	return function()
		local workspace = get_active_tiled_workspace()
		if not workspace then
			hl.dispatch(hl.dsp.pass())
			return
		end

		local action = actions[workspace.tiled_layout] or actions.common
		if type(action) == "function" then
			action()
		elseif action then
			hl.dispatch(action)
		else
			hl.notification.create({
				text = "No action defined for layout: " .. workspace.tiled_layout,
				timeout = timeout.short,
			})
		end
	end
end

function M.toggle_tiled_layout()
	local workspace = get_active_tiled_workspace()
	if not workspace then return end

	local next_layout = workspace.tiled_layout == "scrolling" and "dwindle" or "scrolling"
	hl.workspace_rule({ workspace = workspace.addressable_name, layout = next_layout })
	hl.notification.create({ text = "Layout: " .. next_layout, timeout = timeout.short })
end

function M.has_neighbor(axis, cmp)
	local workspace = get_active_tiled_workspace()
	local win = hl.get_active_window()
	-- Floating windows overlay the layout instead of participating in it,
	-- so they are invisible to neighbor detection in both roles.
	if not workspace or not win or win.floating then return false end

	local cross_axis = axis == "x" and "y" or "x"

	local position = win.at[axis]
	local cross_start = win.at[cross_axis]
	local cross_end = cross_start + win.size[cross_axis]
	for _, candidate in ipairs(workspace:get_windows()) do
		if candidate.address ~= win.address and not candidate.floating and cmp(candidate.at[axis], position) then
			local candidate_start = candidate.at[cross_axis]
			local candidate_end = candidate_start + candidate.size[cross_axis]
			-- A neighbor must overlap perpendicular to the movement direction.
			if candidate_start < cross_end and candidate_end > cross_start then return true end
		end
	end
	return false
end

function M.has_any_neighbor(axis) return M.has_neighbor(axis, M.lt) or M.has_neighbor(axis, M.gt) end

-- Return a keypress-time action dispatching `primary` when a neighbor exists
-- in the given direction, otherwise `fallback`. Focus bindings can supply a
-- native directional action for floats, falling back only if focus stays put.
function M.if_neighbor(axis, cmp, primary, fallback, floating_primary)
	return function()
		local win = floating_primary and hl.get_active_window()
		if win and win.floating then
			hl.dispatch(floating_primary)
			local focused = hl.get_active_window()
			if focused and focused.address ~= win.address then return end
			hl.dispatch(fallback)
			return
		end
		if M.has_neighbor(axis, cmp) then
			hl.dispatch(primary)
		else
			hl.dispatch(fallback)
		end
	end
end

function M.if_any_neighbor(axis, primary, fallback)
	return function()
		if M.has_any_neighbor(axis) then
			hl.dispatch(primary)
		else
			hl.dispatch(fallback)
		end
	end
end

-- Placeholder ID used to rotate two workspaces without collision.
-- Staged with small delays so Hyprland processes each rename in order.
local SWAP_PLACEHOLDER_ID = 99

function M.swap_workspaces(curr_id, target_id)
	if not curr_id or not target_id then return end
	hl.timer(
		function() hl.dispatch(hl.dsp.workspace.change_id({ workspace = target_id, id = SWAP_PLACEHOLDER_ID })) end,
		{ timeout = 1, type = "oneshot" }
	)
	hl.timer(
		function() hl.dispatch(hl.dsp.workspace.change_id({ workspace = curr_id, id = target_id })) end,
		{ timeout = 10, type = "oneshot" }
	)
	hl.timer(
		function() hl.dispatch(hl.dsp.workspace.change_id({ workspace = SWAP_PLACEHOLDER_ID, id = curr_id })) end,
		{ timeout = 20, type = "oneshot" }
	)
end

-- Move the active workspace ID within the same monitor, skipping IDs
-- owned by other monitors. Creates the ID if empty, swaps if occupied.
function M.move_workspace_id(direction)
	local ws = hl.get_active_workspace()
	if not ws then return end

	local curr_id = ws.id
	if not curr_id then return end -- Named workspaces have no numeric position to reorder.
	local target_id = curr_id + direction
	if target_id < 1 then return end

	local target_ws = hl.get_workspace(target_id)
	while target_ws and target_ws.monitor ~= ws.monitor do
		target_id = target_id + direction
		if target_id < 1 then return end
		target_ws = hl.get_workspace(target_id)
	end

	if not target_ws then
		hl.dispatch(hl.dsp.workspace.change_id({ workspace = curr_id, id = target_id }))
	else
		M.swap_workspaces(curr_id, target_id)
	end
end

-- Drop empty workspaces, then compact IDs by monitor name and original ID.
function M.organize_workspaces()
	local by_monitor = {}
	local monitor_names = {}
	local max_id = 0
	for _, ws in ipairs(hl.get_workspaces()) do
		-- Special and named workspaces have no numeric ID in Hyprland 0.57.
		if ws.id and ws.id >= 1 and ws.monitor then
			max_id = math.max(max_id, ws.id)
			local monitor_name = ws.monitor.name
			if not by_monitor[monitor_name] then
				by_monitor[monitor_name] = {}
				table.insert(monitor_names, monitor_name)
			end
			table.insert(by_monitor[monitor_name], ws)
		end
	end

	table.sort(monitor_names)
	local workspace_ids = {}
	local next_temp_id = max_id + 1
	for _, monitor_name in ipairs(monitor_names) do
		local group = by_monitor[monitor_name]
		table.sort(group, function(a, b) return a.id < b.id end)
		local monitor = group[1].monitor
		local active = monitor.active_workspace
		if active and active.id and active.is_empty and not active.is_persistent then
			for _, ws in ipairs(group) do
				if not ws.is_empty then
					-- Switching lets Hyprland release the empty workspace without
					-- changing the focused monitor or moving any windows.
					monitor:set_workspace(ws)
					break
				end
			end
		end

		for _, ws in ipairs(group) do
			-- Switching may already have destroyed the old empty workspace.
			if ws.id then
				local keep = not ws.is_empty or ws.is_persistent or ws.active
				-- Stage even discarded empties until Hyprland releases them,
				-- so they cannot occupy an ID needed by a retained workspace.
				hl.dispatch(hl.dsp.workspace.change_id({ workspace = ws, id = next_temp_id }))
				if keep then table.insert(workspace_ids, next_temp_id) end
				next_temp_id = next_temp_id + 1
			end
		end
	end

	for index, workspace_id in ipairs(workspace_ids) do
		hl.dispatch(hl.dsp.workspace.change_id({ workspace = workspace_id, id = index }))
	end
end

function M.toggle_fullscreen()
	local opts = { action = "toggle", internal = 2, client = 2 }
	-- prevent helium from going fullscreen and hiding sidebar
	local window = hl.get_active_window()
	if window then
		local class = window.class
		if class == "helium" or class == "brave-origin-nightly" then opts.client = 0 end
	end
	hl.dispatch(hl.dsp.window.fullscreen_state(opts))
end

return M
