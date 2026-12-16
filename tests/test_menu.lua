local config = require("honcho.config")
local h = require("tests.helpers")
local honcho = require("honcho")
local menu = require("honcho.menu")
local eq = MiniTest.expect.equality

local noop = h.noop
local notifications, restore_notify

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			notifications, restore_notify = h.capture_notifications()
		end,
		post_case = function()
			h.close_pickers()
			restore_notify()
			config.setup()
		end,
	},
})

local function texts(chunks)
	return vim.tbl_map(function(c)
		return c[1]
	end, chunks)
end

local function cmd(label, extra)
	return vim.tbl_extend("force", { label = label, action = noop }, extra or {})
end
local sep = { label = "---", action = false }

T["rows"] = MiniTest.new_set()

T["rows"]["hide disabled-by-enabled items and keep source indexes"] = function()
	local ctx = { mode = "n" }
	local seen
	local rows = menu.rows({
		cmd("a", { enabled = false }),
		cmd("b", {
			enabled = function(c)
				seen = c
				return true
			end,
		}),
		sep,
	}, ctx)
	eq(#rows, 2)
	eq({ rows[1].entry.label, rows[1].index, rows[1].idx, rows[1].selectable }, { "b", 2, 1, true })
	eq(seen, ctx)
	eq({ rows[2].heading, rows[2].selectable, rows[2].text }, { true, false, "" })
end

T["rows"]["disabled items are not selectable"] = function()
	local rows = menu.rows({
		cmd("a", { disabled = "checks failing" }),
		cmd("b", {
			disabled = function()
				return false
			end,
		}),
	}, {})
	eq({ rows[1].selectable, rows[1].reason }, { false, "checks failing" })
	eq({ rows[2].selectable, rows[2].reason }, { true, nil })
end

T["rows"]["search text covers label and description"] = function()
	eq(menu.rows({ cmd("a", { desc = "more" }) }, {})[1].text, "a more")
end

T["format"] = MiniTest.new_set()

T["format"]["renders icon, label, description in their colors"] = function()
	local rows = menu.rows({ cmd("fmt", { icon = "*", desc = "via LSP", color = "#7aa2f7" }) }, {})
	local chunks = menu.formatter(rows)(rows[1])
	eq(texts(chunks), { "*  ", "fmt", "  via LSP" })
	eq(chunks[2][2], "HonchoColor7AA2F7")
	eq(chunks[3][2], "Comment")
end

T["format"]["follows the theme without a color"] = function()
	local rows = menu.rows({ cmd("a") }, {})
	eq(menu.formatter(rows)(rows[1])[1][2], "Normal")
end

T["format"]["reads colors at draw time"] = function()
	local rows = menu.rows({ cmd("a"), sep }, {})
	local format = menu.formatter(rows)
	config.setup({ colors = { fg = "#010203", neutral = "#040506" } })
	eq(format(rows[1])[1][2], "HonchoColor010203")
	eq(format(rows[2]), { { "---", "HonchoColor040506" } })
end

T["format"]["shows the disabled reason grayed out"] = function()
	local rows = menu.rows({ cmd("Merge", { color = "danger", desc = "squash", disabled = "checks failing" }) }, {})
	eq(menu.formatter(rows)(rows[1]), { { "Merge", "Comment" }, { "  checks failing", "Comment" } })
end

T["format"]["aligns shortcut keys"] = function()
	local rows = menu.rows({ cmd("a", { key = "m" }), cmd("b") }, {})
	local format = menu.formatter(rows)
	eq(texts(format(rows[1])), { "m ", "a" })
	eq(texts(format(rows[2])), { "  ", "b" })
end

T["format"]["marks submenus"] = function()
	local rows = menu.rows({ { label = "More", items = {} } }, {})
	eq(texts(menu.formatter(rows)(rows[1])), { "More", "  " .. config.options.icons.submenu })
end

T["separator"] = function()
	eq(honcho.separator(), { label = "───────────", action = false })
	eq(honcho.separator("edit").label, "─────────── edit")
	config.setup({ separator = { char = "-", width = 3 } })
	eq(honcho.separator("x").label, "--- x")
end

T["open"] = MiniTest.new_set()

T["open"]["reports invalid items instead of opening"] = function()
	eq(honcho.menu("T", { { "a", noop } }), nil)
	eq(#notifications, 1)
	eq(notifications[1].title, "Honcho · Config Error")
	eq(notifications[1].msg, "T: items[1].label must be a string (positional entries are not supported)")
end

T["open"]["reports a missing snacks.nvim"] = function()
	local loaded = package.loaded.snacks
	package.loaded.snacks = nil
	package.preload.snacks = function()
		error("not installed")
	end
	local ok, picker = pcall(honcho.menu, "T", { cmd("a") })
	package.preload.snacks = nil
	package.loaded.snacks = loaded
	eq({ ok, picker }, { true, nil })
	eq(notifications[1].title, "Honcho · Missing Dependency")
end

T["open"]["runs the action without arguments, then on_close"] = function()
	local calls = {}
	local p = honcho.menu("T", {
		cmd("a", {
			action = function(...)
				calls[#calls + 1] = select("#", ...)
			end,
		}),
	}, {
		on_cancel = function()
			calls[#calls + 1] = "cancel"
		end,
		on_close = function()
			calls[#calls + 1] = "close"
		end,
	})
	h.picker(1)
	h.action(p, "confirm")
	h.wait_for(function()
		return #calls == 2
	end)
	eq(calls, { 0, "close" })
	eq(p.closed, true)
end

T["open"]["runs vim commands"] = function()
	local p = honcho.menu("T", { { label = "a", action = "let g:honcho_ran = 1" } })
	h.picker(1)
	h.action(p, "confirm")
	h.wait_for(function()
		return vim.g.honcho_ran == 1
	end)
	eq(vim.g.honcho_ran, 1)
end

T["open"]["cancelling calls on_cancel, then on_close"] = function()
	local calls = {}
	local p = honcho.menu("T", { cmd("a") }, {
		on_cancel = function()
			calls[#calls + 1] = "cancel"
		end,
		on_close = function()
			calls[#calls + 1] = "close"
		end,
	})
	h.picker(1)
	p:close()
	h.wait_for(function()
		return #calls == 2
	end)
	eq(calls, { "cancel", "close" })
end

T["open"]["evaluates item functions with the context"] = function()
	local p = honcho.picker("T", function(ctx)
		return { cmd("mode " .. ctx.mode) }
	end)()
	h.picker(1)
	eq(h.labels(p), { "mode n" })
end

T["open"]["leaves a leading separator"] = function()
	local p = honcho.menu("T", { sep, cmd("a"), cmd("b") })
	h.picker(3)
	eq(h.settle(p, 2), 2)
end

T["open"]["skips separators and disabled items when moving"] = function()
	local p = honcho.menu("T", { cmd("a"), sep, cmd("x", { disabled = true }), cmd("b") })
	h.picker(4)
	h.action(p, "list_down")
	eq(p.list.cursor, 4)
	h.action(p, "list_up")
	eq(p.list.cursor, 1)
end

T["open"]["wraps past a trailing separator"] = function()
	local p = honcho.menu("T", { cmd("a"), cmd("b"), sep })
	h.picker(3)
	p.list:view(2)
	h.action(p, "list_down")
	eq(p.list.cursor, 1)
end

T["open"]["ignores confirming separators, disabled items and empty results"] = function()
	local p = honcho.menu("T", { cmd("a"), sep, cmd("x", { disabled = "no" }) })
	h.picker(3)
	p.opts.confirm(p, p.list:get(2))
	p.opts.confirm(p, p.list:get(3))
	p.opts.confirm(p, nil)
	eq(p.closed == true, false)
end

T["open"]["hides headings while filtering"] = function()
	local p = honcho.menu("T", { cmd("alpha"), sep, cmd("beta") })
	h.picker(3)
	p.input:set("alp")
	p:find()
	h.wait_for(function()
		return p.list:count() == 1
	end)
	eq(p.list:count(), 1)
	eq(p.list:get(1).entry.label, "alpha")
end

T["open"]["starts on the focused item"] = function()
	local p = honcho.menu("T", { cmd("a", { enabled = false }), cmd("b"), cmd("c") }, { focus = 3 })
	h.picker(2)
	eq(h.settle(p, 2), 2)
	h.close_pickers()
	p = honcho.menu("T", { cmd("a"), cmd("b"), cmd("c") }, {
		focus = function(item)
			return item.label == "c"
		end,
	})
	h.picker(3)
	eq(h.settle(p, 3), 3)
end

T["open"]["sizes the window to its rows"] = function()
	local p = honcho.menu("Short", { cmd("One"), cmd("Two", { desc = "longer description" }) })
	h.picker(2)
	vim.wait(50)
	local width = vim.api.nvim_win_get_width(p.list.win.win)
	local height = vim.api.nvim_win_get_height(p.list.win.win)
	MiniTest.expect.equality(width < 40 and width >= #"Two  longer description", true)
	MiniTest.expect.equality(height >= 2 and height <= 3, true)
end

T["open"]["colors its own border only"] = function()
	vim.api.nvim_set_hl(0, "FloatBorder", { fg = 0x111111 })
	honcho.menu("T", { cmd("a") }, { border_color = "danger" })
	h.picker(1)
	local found = false
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		found = found or vim.wo[win].winhighlight:match("FloatBorder:HonchoDanger") ~= nil
	end
	eq(found, true)
	eq(vim.api.nvim_get_hl(0, { name = "FloatBorder" }), { fg = 0x111111 })
end

T["open"]["passes snacks options through"] = function()
	config.setup({ advanced = { snacks = { prompt = "> " } } })
	local p = honcho.menu("T", { cmd("a") }, { source = "mine", snacks = { prompt = "? " } })
	h.picker(1)
	eq({ p.opts.source, p.opts.prompt }, { "mine", "? " })
end

T["keys"] = MiniTest.new_set()

T["keys"]["focus the list and run their item"] = function()
	local ran
	local p = honcho.menu("T", {
		cmd("a", { key = "a" }),
		cmd("b", {
			key = "b",
			action = function()
				ran = "b"
			end,
		}),
	})
	h.picker(2)
	h.wait_for(function()
		return vim.api.nvim_get_current_win() == p.list.win.win
	end)
	eq(vim.api.nvim_get_current_win(), p.list.win.win)
	eq(vim.fn.maparg("b", "n", false, true).buffer, 1)
	vim.api.nvim_feedkeys("b", "x", false)
	h.wait_for(function()
		return ran ~= nil
	end)
	eq(ran, "b")
end

T["submenus"] = MiniTest.new_set()

local function submenu_items(log)
	return {
		cmd("top"),
		{
			label = "More",
			items = {
				cmd("deep", {
					action = function()
						log[#log + 1] = "deep"
					end,
				}),
			},
		},
	}
end

T["submenus"]["open and run their items"] = function()
	local log = {}
	local p = honcho.menu("T", submenu_items(log), {
		on_close = function()
			log[#log + 1] = "close"
		end,
	})
	h.picker(2)
	h.select(p, "More")
	h.action(p, "confirm")
	local child = h.picker(1)
	eq(child.title, "More")
	eq(h.labels(child), { "deep" })
	h.action(child, "confirm")
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "deep", "close" })
end

T["submenus"]["go back to their parent"] = function()
	local p = honcho.menu("T", submenu_items({}))
	h.picker(2)
	h.select(p, "More")
	h.action(p, "confirm")
	local child = h.picker(1)
	h.action(child, "honcho_back")
	local parent = h.picker(2)
	eq(parent.title, "T")
	eq(h.labels(parent), { "top", "More" })
end

T["submenus"]["cancel through to the root callbacks once"] = function()
	local log = {}
	local p = honcho.menu("T", submenu_items(log), {
		on_cancel = function()
			log[#log + 1] = "cancel"
		end,
		on_close = function()
			log[#log + 1] = "close"
		end,
	})
	h.picker(2)
	h.select(p, "More")
	h.action(p, "confirm")
	h.picker(1):close()
	h.wait_for(function()
		return #log == 2
	end)
	vim.wait(50)
	eq(log, { "cancel", "close" })
end

T["confirm items"] = MiniTest.new_set()

T["confirm items"]["ask before running"] = function()
	local ran = false
	local p = honcho.menu("T", {
		cmd("Delete", {
			confirm = { title = "Delete it?", lines = { "Cannot be undone" } },
			action = function()
				ran = true
			end,
		}),
	})
	h.picker(1)
	h.action(p, "confirm")
	local dialog = h.picker(3)
	eq(dialog.title, "Delete it?")
	eq(h.labels(dialog), { "Cannot be undone", "───────────", "Cancel", "Delete" })
	eq(ran, false)
	h.select(dialog, "Delete")
	h.action(dialog, "confirm")
	h.wait_for(function()
		return ran
	end)
	eq(ran, true)
end

T["confirm items"]["cancel without running"] = function()
	local log = {}
	local p = honcho.menu("T", {
		cmd("Delete", {
			confirm = true,
			action = function()
				log[#log + 1] = "ran"
			end,
		}),
	}, {
		on_cancel = function()
			log[#log + 1] = "cancel"
		end,
	})
	h.picker(1)
	h.action(p, "confirm")
	local dialog = h.picker(2)
	eq(dialog.title, "Delete?")
	h.action(dialog, "confirm")
	h.wait_for(function()
		return #log > 0
	end)
	vim.wait(50)
	eq(log, { "cancel" })
end

T["context"] = MiniTest.new_set()

T["context"]["captures the visual range"] = function()
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "1", "2", "3", "4" })
	local ctx
	vim.keymap.set("x", "<F2>", function()
		ctx = require("honcho.context").capture()
	end)
	vim.api.nvim_feedkeys(vim.keycode("2GVj<F2><Esc>"), "x", false)
	vim.keymap.del("x", "<F2>")
	eq({ ctx.mode, ctx.range }, { "V", { 2, 3 } })
	eq(ctx.buf, vim.api.nvim_get_current_buf())
end

T["chunks"] = MiniTest.new_set()

local function joined(chunks)
	return table.concat(texts(chunks))
end

T["chunks"]["draws each piece in its own color, the rest in the description color"] = function()
	local desc = { { "ok ", "#7aa2f7" }, { "plain" }, { "  note", "danger" } }
	local rows = menu.rows({ cmd("fmt", { icon = "*", desc = desc }) }, {})
	local chunks = menu.formatter(rows)(rows[1])
	eq(texts(chunks), { "*  ", "fmt", "  ", "ok ", "plain", "  note" })
	eq(chunks[4][2], "HonchoColor7AA2F7")
	eq(chunks[5][2], "Comment")
	eq(chunks[6][2], "HonchoDanger")
end

T["chunks"]["keep one aligned column with string descriptions"] = function()
	local rows = menu.rows({
		cmd("a", { desc = { { "x", "info" }, { " one" } } }),
		cmd("longer", { desc = "two" }),
	}, {})
	local format = menu.formatter(rows)
	eq(vim.fn.stridx(joined(format(rows[1])), "x one"), vim.fn.stridx(joined(format(rows[2])), "two"))
end

T["chunks"]["are searched and inspected as their joined text"] = function()
	local desc = { { "ab", "info" }, { "cd" } }
	eq(menu.rows({ cmd("a", { desc = desc }) }, {})[1].text, "a abcd")
	local p = honcho.menu("T", { cmd("A label", { desc = desc }) })
	h.picker(1)
	h.action(p, "honcho_inspect")
	eq(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "A label", "", "abcd" })
	vim.api.nvim_feedkeys("q", "x", false)
	vim.wait(30)
end

T["chunks"]["are cut across pieces by display width, ending with ..."] = function()
	local rows = menu.rows({
		cmd("short", { desc = { { string.rep("a", 5), "info" }, { string.rep("b", 100), "danger" } } }),
	}, {})
	local chunks = menu.formatter(rows, { width = 40 })(rows[1])
	local line = joined(chunks)
	eq(vim.fn.strdisplaywidth(line) <= 40 - config.options.advanced.layout.padding_x, true)
	eq(line:sub(-3), "...")
	eq(chunks[#chunks][2], "HonchoDanger")
	eq(chunks[#chunks][1]:sub(1, 1), "b")
end

T["chunks"]["are dropped with no room left, like a string"] = function()
	local rows = menu.rows({ cmd(string.rep("l", 100), { desc = { { "desc", "info" } } }) }, {})
	eq(joined(menu.formatter(rows, { width = 40 })(rows[1])):find("desc", 1, true), nil)
end

T["chunks"]["give way to the reason of a disabled row"] = function()
	local rows = menu.rows({ cmd("a", { desc = { { "x", "info" } }, disabled = "no" }) }, {})
	eq(menu.formatter(rows)(rows[1]), { { "a", "Comment" }, { "  no", "Comment" } })
end

T["icon_color"] = MiniTest.new_set()

T["icon_color"]["colors the icon alone, the label keeps its color"] = function()
	local rows = menu.rows({ cmd("fmt", { icon = "*", color = "info", icon_color = "danger" }) }, {})
	local chunks = menu.formatter(rows)(rows[1])
	eq(chunks[1], { "*  ", "HonchoDanger" })
	eq(chunks[2], { "fmt", "HonchoInfo" })
end

T["icon_color"]["is ignored on a disabled row, and absent means the label color"] = function()
	local rows = menu.rows({ cmd("a", { icon = "*", color = "info", icon_color = "danger", disabled = "no" }), cmd("b", { icon = "*", color = "info" }) }, {})
	local format = menu.formatter(rows)
	eq(format(rows[1])[1][2], "Comment")
	eq(format(rows[2])[1][2], "HonchoInfo")
end

return T
