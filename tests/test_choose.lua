local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({ hooks = { post_case = h.close_pickers } })

local choices = {
	{ value = "merge", desc = "keep history" },
	{ value = "squash", color = "#00ff00" },
	{ value = "rebase", label = "Rebase" },
}

local function run(opts, steps)
	local result
	honcho.choose("Method", choices, opts, function(values)
		result = values
	end)
	local p = h.picker(3)
	steps(p)
	h.wait_for(function()
		return result ~= nil
	end)
	return result
end

T["returns the row under the cursor"] = function()
	eq(
		run({}, function(p)
			h.select(p, "Rebase")
			h.action(p, "confirm")
		end),
		{ "rebase" }
	)
end

T["starts on the current value in single mode"] = function()
	honcho.choose("Method", choices, { selected = { "squash" } }, h.noop)
	local p = h.picker(3)
	eq(h.settle(p, 2), 2)
end

T["formats a colored dot, the label and the description"] = function()
	honcho.choose("Method", choices, { selected = { "merge" } }, h.noop)
	local p = h.picker(3)
	local rows = p:items()
	eq(p.opts.format(rows[1]), { { "merge", "Bold" }, { "  keep history", "Comment" } })
	eq(p.opts.format(rows[2]), { { "● ", "HonchoColor00FF00" }, { "squash" } })
end

T["multi preselects and applies toggles"] = function()
	eq(
		run({ multi = true, selected = { "merge" } }, function(p)
			vim.wait(30)
			h.select(p, "squash")
			h.action(p, "select_and_next")
			h.action(p, "confirm")
		end),
		{ "merge", "squash" }
	)
end

T["multi returns nothing when every preselection is untoggled"] = function()
	eq(
		run({ multi = true, selected = { "merge" } }, function(p)
			vim.wait(30)
			h.select(p, "merge")
			h.action(p, "select_and_next")
			h.action(p, "confirm")
		end),
		{}
	)
end

T["multi takes the cursor row when nothing was selected"] = function()
	eq(
		run({ multi = true }, function(p)
			h.select(p, "squash")
			h.action(p, "confirm")
		end),
		{ "squash" }
	)
end

T["cancelling calls on_cancel and on_close, never on_done"] = function()
	local log = {}
	honcho.choose("Method", choices, {
		on_cancel = function()
			log[#log + 1] = "cancel"
		end,
		on_close = function()
			log[#log + 1] = "close"
		end,
	}, function()
		log[#log + 1] = "done"
	end)
	h.picker(3):close()
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "cancel", "close" })
end

return T
