local config = require("honcho.config")
local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local notifications, restore_notify

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			notifications, restore_notify = h.capture_notifications()
			vim.cmd("silent! only | enew!")
		end,
		post_case = function()
			h.close_pickers()
			restore_notify()
			config.setup()
		end,
	},
})

---@return table log, HonchoActions registry
local function registry(extra)
	local log = {}
	local function run(name)
		return function(ctx)
			log[#log + 1] = { name, ctx and ctx.win }
		end
	end
	local reg = honcho.actions(vim.tbl_extend("force", {
		namespace = "demo",
		actions = {
			{ id = "open", label = "Open", icon = "*", color = "info", desc = "opens it", run = run("open") },
			{ id = "close", label = "Close", run = run("close") },
			{ id = "hidden", label = "Hidden", run = run("hidden"), enabled = false },
			{ id = "locked", label = "Locked", run = run("locked"), disabled = "no rights" },
		},
	}, extra or {}))
	return log, reg
end

T["builds a <Plug> map per action that runs with the context"] = function()
	local log, reg = registry()
	eq(reg.plug("open"), "<Plug>(demo-open)")
	eq(vim.fn.maparg("<Plug>(demo-open)", "n", false, true).desc, "Open")
	eq(vim.fn.maparg("<Plug>(demo-open)", "x", false, true).desc, "Open")
	vim.api.nvim_feedkeys(vim.keycode("<Plug>(demo-open)"), "x", false)
	eq(log, { { "open", vim.api.nvim_get_current_win() } })
	eq(reg.get("close").label, "Close")
	eq(reg.get("nope"), nil)
end

T["maps nothing by default"] = function()
	registry()
	eq(vim.fn.maparg("<leader>x", "n"), "")
	eq(vim.api.nvim_buf_get_keymap(0, "n")[1], nil)
end

T["apply_keys maps user keys in the buffer, and skips false and unknown ids"] = function()
	local log, reg = registry()
	reg.apply_keys(0, { open = "<leader>zo", close = false, nothing = "<leader>zn" })
	eq(vim.fn.maparg("<leader>zo", "n", false, true).buffer, 1)
	eq(vim.fn.maparg("<leader>zo", "x", false, true).buffer, 1)
	eq(vim.fn.maparg("<leader>zn", "n"), "")
	eq(reg.keys, { open = "<leader>zo" })
	vim.api.nvim_feedkeys(vim.keycode("<leader>zo"), "x", false)
	eq(log[1][1], "open")
	reg.apply_keys(0, { open = false })
	eq(reg.keys.open, nil)
end

T["menu lists the actions with groups as separators"] = function()
	local _, reg = registry()
	reg.apply_keys(0, { open = "<leader>zo" })
	local p = reg.menu("Demo", { { group = "Main", "open", "hidden" }, { group = "", "close", "locked" } })
	h.picker(5)
	local rows = p:items()
	local labels = vim.tbl_map(function(r)
		return r.entry.label
	end, rows)
	eq(labels, { "───────────" .. " Main", "Open", "───────────", "Close", "Locked" })
	eq(rows[2].entry.hint, "<leader>zo")
	eq({ rows[2].entry.icon, rows[2].entry.color, rows[2].entry.desc }, { "*", "info", "opens it" })
	eq({ rows[5].selectable, rows[5].reason }, { false, "no rights" })
end

T["menu accepts plain ids and runs the action with the context"] = function()
	local log, reg = registry()
	local win = vim.api.nvim_get_current_win()
	local p = reg.menu("Demo", { "close", "open" })
	h.picker(2)
	h.select(p, "Open")
	h.action(p, "confirm")
	h.wait_for(function()
		return #log == 1
	end)
	eq(log, { { "open", win } })
end

T["menu shows the hint of the keys and passes menu options"] = function()
	local _, reg = registry()
	local p = reg.menu("Demo", { "open", "close" }, { auto_keys = true })
	h.picker(2)
	eq(vim.tbl_map(function(r)
		return r.entry.key
	end, p:items()), { "o", "c" })
end

T["menu reports an unknown id instead of opening"] = function()
	local _, reg = registry()
	eq(reg.menu("Demo", { "open", { group = "g", "missing" } }), nil)
	eq(notifications[1].msg, 'Demo: unknown action "missing"')
end

T["validates the spec"] = function()
	local cases = {
		{ nil, "actions: spec must be a table" },
		{ { actions = {} }, "actions: spec.namespace must be a non-empty string of letters, digits, `_` and `-`" },
		{ { namespace = "a b", actions = {} }, "actions: spec.namespace must be a non-empty string of letters, digits, `_` and `-`" },
		{ { namespace = "a" }, "actions: spec.actions must be a list" },
		{ { namespace = "a", actions = { 1 } }, "actions: actions[1] must be a table" },
		{ { namespace = "a", actions = { { label = "x", run = h.noop } } }, "actions: actions[1].id must be a non-empty string of letters, digits, `_` and `-`" },
		{ { namespace = "a", actions = { { id = "x", run = h.noop } } }, "actions: actions[1].label must be a string" },
		{ { namespace = "a", actions = { { id = "x", label = "x" } } }, "actions: actions[1].run must be a function" },
		{
			{ namespace = "a", actions = { { id = "x", label = "x", run = h.noop }, { id = "x", label = "y", run = h.noop } } },
			'actions: actions[2].id "x" is used twice',
		},
	}
	for _, case in ipairs(cases) do
		local before = #notifications
		eq(honcho.actions(case[1]), nil)
		eq(notifications[before + 1].msg, case[2])
	end
end

return T
