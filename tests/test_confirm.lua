local config = require("honcho.config")
local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({
	hooks = {
		post_case = function()
			h.close_pickers()
			config.setup()
		end,
	},
})

local function open(log, extra)
	return honcho.confirm(vim.tbl_extend("force", {
		title = "Merge #12",
		lines = { "Squash and merge into main" },
		label = "Merge",
		on_confirm = function()
			log[#log + 1] = "confirm"
		end,
		on_cancel = function()
			log[#log + 1] = "cancel"
		end,
		on_close = function()
			log[#log + 1] = "close"
		end,
	}, extra or {}))
end

T["lists the lines, then Cancel and the confirm button"] = function()
	local p = open({})
	h.picker(4)
	eq(h.labels(p), { "Squash and merge into main", "───────────", "Cancel", "Merge" })
	eq(p.opts.source, "honcho_confirm")
end

T["starts on Cancel, so <CR> alone confirms nothing"] = function()
	local log = {}
	local p = open(log)
	h.picker(4)
	eq(h.settle(p, 3), 3)
	h.action(p, "confirm")
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "cancel", "close" })
end

T["confirms on the confirm button"] = function()
	local log = {}
	local p = open(log)
	h.picker(4)
	h.select(p, "Merge")
	h.action(p, "confirm")
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "confirm", "close" })
end

T["closing cancels"] = function()
	local log = {}
	open(log)
	h.picker(4):close()
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "cancel", "close" })
end

T["can start on the confirm button"] = function()
	config.setup({ confirm = { focus = "confirm" } })
	local p = open({}, { lines = {} })
	h.picker(2)
	eq(h.settle(p, 2), 2)
end

T["rejects a spec without on_confirm"] = function()
	local notifications, restore = h.capture_notifications()
	eq(honcho.confirm({ title = "x" }), nil)
	restore()
	eq(notifications[1].msg, "confirm.on_confirm must be a function")
end

return T
