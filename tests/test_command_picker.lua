local command_picker = require("honcho.command_picker")
local config = require("honcho.config")
local eq = MiniTest.expect.equality

local noop = function() end

local function fg_of(group)
	return vim.api.nvim_get_hl(0, { name = group }).fg
end

local notifications
local real_notify = vim.notify
local open_picker

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			notifications = {}
			vim.notify = function(msg, level, opts)
				notifications[#notifications + 1] = { msg = msg, level = level, title = opts and opts.title }
			end
		end,
		post_case = function()
			vim.notify = real_notify
			config.setup()
			if open_picker and not open_picker.closed then
				open_picker:close()
			end
			open_picker = nil
		end,
	},
})

T["validate"] = MiniTest.new_set()

T["validate"]["accepts every documented field"] = function()
	eq(
		command_picker.validate({
			{ label = "a", action = noop, color = "#FF8800", description = "d", icon = "i" },
			{ label = "b", action = "Explore" },
			{ label = "---", action = false },
		}, { border_color = "#7aa2f7", width = 30 }),
		nil
	)
end

T["validate"]["rejects bad entries"] = function()
	local cases = {
		{ { { "label", noop } }, "commands[1].label must be a string (positional entries are not supported)" },
		{ { { label = "a" } }, "commands[1].action must be a function, a vim command string, or false" },
		{ { { label = "a", action = true } }, "commands[1].action must be a function, a vim command string, or false" },
		{ { { label = "a", action = noop, color = "red" } }, "commands[1].color must be a hex color like '#FF8800'" },
		{ { { label = "a", action = noop, icon = 1 } }, "commands[1].icon must be a string" },
		{ { { label = "a", action = noop, description = 1 } }, "commands[1].description must be a string" },
		{ { "a" }, "commands[1] must be a table" },
		{ { x = 1 }, "commands must be a list of entries" },
	}
	for _, case in ipairs(cases) do
		eq(command_picker.validate(case[1], {}), case[2])
	end
end

T["validate"]["rejects bad opts"] = function()
	local cmds = { { label = "a", action = noop } }
	eq(command_picker.validate(cmds, { border_color = "blue" }), "opts.border_color must be a hex color like '#7aa2f7'")
	eq(command_picker.validate(cmds, { width = 0 }), "opts.width must be a positive number")
end

T["items"] = function()
	local cmds = { { label = "a", action = noop }, { label = "---", action = false } }
	local items = command_picker.items(cmds)
	eq(#items, 2)
	eq({ items[1].text, items[1].is_separator, items[1].cmd }, { "a", false, cmds[1] })
	eq({ items[2].text, items[2].is_separator }, { "", true })
end

T["width"] = function()
	eq(command_picker.width({ { label = "ab" }, { label = "日本語" } }), 8)
end

T["format"] = MiniTest.new_set()

T["format"]["uses the configured fg set after load"] = function()
	config.setup({ defaults = { color = { fg = "#010203" } } })
	local row = command_picker.format(command_picker.items({ { label = "a", action = noop } })[1])
	eq(row[1][1], "a")
	eq(fg_of(row[1][2]), 0x010203)
end

T["format"]["uses neutral for separators"] = function()
	config.setup({ defaults = { color = { neutral = "#040506" } } })
	local row = command_picker.format(command_picker.items({ { label = "---", action = false } })[1])
	eq(fg_of(row[1][2]), 0x040506)
end

T["format"]["renders icon, color and description"] = function()
	local row = command_picker.format(command_picker.items({
		{ label = "fmt", action = noop, icon = "*", description = "via LSP", color = "#7aa2f7" },
	})[1])
	eq(#row, 3)
	eq(row[1][1], "* ")
	eq(row[2][1], "fmt")
	eq(row[1][2], row[2][2])
	eq(fg_of(row[2][2]), 0x7aa2f7)
	eq(row[3], { "  via LSP", "Comment" })
end

T["run"] = MiniTest.new_set()

T["run"]["calls functions"] = function()
	local called = false
	command_picker.run(function()
		called = true
	end)
	eq(called, true)
end

T["run"]["executes vim commands"] = function()
	command_picker.run("let g:honcho_ran = 1")
	eq(vim.g.honcho_ran, 1)
end

-- Integration with a real Snacks picker

local function open(cmds, opts)
	open_picker = command_picker.picker("Test", cmds, opts)()
	vim.wait(1000, function()
		return open_picker.list:count() == #cmds
	end)
	return open_picker
end

local function settle(p, cursor)
	vim.wait(500, function()
		return p.list.cursor == cursor
	end)
	return p.list.cursor
end

local sep = { label = "---", action = false }
local function cmd(label)
	return { label = label, action = noop }
end

T["picker"] = MiniTest.new_set()

T["picker"]["does not open with an invalid config"] = function()
	eq(command_picker.picker("T", { { "a", noop } })(), nil)
	eq(#notifications, 1)
	eq(notifications[1].title, "Honcho · Config Error")
	eq(notifications[1].level, vim.log.levels.ERROR)
end

T["picker"]["leaves a leading separator"] = function()
	local p = open({ sep, cmd("a"), cmd("b") })
	eq(settle(p, 2), 2)
end

T["picker"]["skips separators moving down and up"] = function()
	local p = open({ cmd("a"), sep, sep, cmd("b") })
	p:action("list_down")
	eq(p.list.cursor, 4)
	p:action("list_up")
	eq(p.list.cursor, 1)
end

T["picker"]["wraps past a trailing separator"] = function()
	local p = open({ cmd("a"), cmd("b"), sep })
	p.list:view(2)
	p:action("list_down")
	eq(p.list.cursor, 1)
end

T["picker"]["confirm runs the action and closes"] = function()
	local ran = false
	local p = open({ {
		label = "a",
		action = function()
			ran = true
		end,
	} })
	p:action("confirm")
	eq(ran, true)
	eq(p.closed, true)
end

T["picker"]["confirm ignores separators and empty results"] = function()
	local p = open({ cmd("a"), sep })
	p.opts.confirm(p, p.list:get(2))
	p.opts.confirm(p, nil)
	eq(p.closed == true, false)
end

T["picker"]["restores the border color on close"] = function()
	vim.api.nvim_set_hl(0, "FloatBorder", { link = "Normal" })
	local p = open({ cmd("a") }, { border_color = "#7aa2f7" })
	eq(vim.api.nvim_get_hl(0, { name = "FloatBorder" }).fg, 0x7aa2f7)
	p:close()
	eq(vim.api.nvim_get_hl(0, { name = "FloatBorder" }), { link = "Normal" })
end

return T
