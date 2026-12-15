local config = require("honcho.config")
local focus = require("honcho.focus")
local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local noop = h.noop

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			vim.cmd("silent! only | enew!")
			vim.api.nvim_buf_set_lines(0, 0, -1, false, { "hello world", "second line", "third" })
		end,
		post_case = function()
			h.close_pickers()
			config.setup()
		end,
	},
})

---@return integer win, integer row, integer col
local function where()
	local cursor = vim.api.nvim_win_get_cursor(0)
	return vim.api.nvim_get_current_win(), cursor[1], cursor[2]
end

---@param cursor integer[]
---@param keys? string
local function place(cursor, keys)
	vim.api.nvim_win_set_cursor(0, cursor)
	if keys then
		vim.cmd.normal({ args = { keys }, bang = true })
	end
end

---@param fn fun(p: snacks.Picker)
local function with_menu(items, opts, fn)
	honcho.menu("T", items, opts)
	local p = h.picker(1)
	fn(p)
	vim.wait(100)
end

T["snapshot"] = MiniTest.new_set()

T["snapshot"]["captures window, buffer, cursor and normal mode"] = function()
	place({ 2, 4 })
	local snap = honcho.focus.capture()
	eq({ snap.win, snap.buf, snap.cursor, snap.mode }, { vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf(), { 2, 4 }, "n" })
end

T["snapshot"]["captures a Visual selection with its anchor"] = function()
	place({ 1, 1 }, "vll")
	local snap = focus.capture()
	eq({ snap.mode, snap.anchor, snap.cursor }, { "v", { 1, 1 }, { 1, 3 } })
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
end

T["snapshot"]["restores the window and the cursor"] = function()
	place({ 3, 2 })
	local snap = honcho.focus.capture()
	vim.cmd("vsplit | enew")
	eq(honcho.focus.restore(snap), true)
	eq({ where() }, { snap.win, 3, 2 })
end

T["snapshot"]["keeps the cursor when the text changed"] = function()
	place({ 3, 2 })
	local snap = focus.capture()
	vim.api.nvim_buf_set_lines(0, 0, 1, false, { "hello", "inserted" })
	place({ 1, 0 })
	focus.restore(snap)
	eq({ select(2, where()) }, { 1, 0 })
end

T["snapshot"]["reports a window that is gone"] = function()
	vim.cmd("vsplit")
	local snap = focus.capture()
	vim.cmd("close")
	eq(focus.restore(snap), false)
end

T["snapshot"]["restores a Visual selection"] = function()
	place({ 1, 1 }, "vll")
	local snap = focus.capture()
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
	place({ 3, 0 })
	focus.restore(snap)
	eq(vim.fn.mode(), "v")
	eq({ vim.fn.getpos("v")[2], vim.fn.getpos("v")[3], select(2, where()), select(3, where()) }, { 1, 2, 1, 3 })
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
end

T["snapshot"]["restores a linewise selection"] = function()
	place({ 1, 1 }, "Vj")
	local snap = focus.capture()
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
	focus.restore(snap)
	eq(vim.fn.mode(), "V")
	eq({ vim.fn.line("v"), vim.fn.line(".") }, { 1, 2 })
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
end

T["menu"] = MiniTest.new_set()

T["menu"]["gives the focus back on cancel"] = function()
	place({ 2, 5 })
	local win = vim.api.nvim_get_current_win()
	vim.cmd("vsplit | enew")
	vim.api.nvim_set_current_win(win)
	with_menu({ { label = "a", action = noop } }, {}, function(p)
		p:close()
	end)
	eq({ where() }, { win, 2, 5 })
end

T["menu"]["restores the cursor before the action, which runs in the original window"] = function()
	place({ 2, 5 })
	local win, seen = vim.api.nvim_get_current_win(), nil
	with_menu({
		{
			label = "a",
			action = function()
				seen = { where() }
			end,
		},
	}, {}, function(p)
		h.action(p, "confirm")
	end)
	eq(seen, { win, 2, 5 })
end

T["menu"]["keeps a Visual selection for the action"] = function()
	place({ 1, 1 }, "vll")
	local seen
	with_menu({
		{
			label = "a",
			action = function()
				seen = { vim.fn.mode(), vim.fn.getpos("v")[3], vim.fn.getpos(".")[3] }
			end,
		},
	}, {}, function(p)
		h.action(p, "confirm")
	end)
	eq(seen, { "v", 2, 4 })
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
end

T["menu"]["does not move a cursor on a buffer the menu changed"] = function()
	place({ 3, 2 })
	with_menu({
		{
			label = "a",
			action = function()
				vim.api.nvim_buf_set_lines(0, 0, 1, false, { "x", "y" })
				vim.api.nvim_win_set_cursor(0, { 1, 0 })
			end,
		},
	}, {}, function(p)
		h.action(p, "confirm")
	end)
	eq({ select(2, where()) }, { 1, 0 })
end

T["menu"]["gives the focus back after a submenu and a confirmation"] = function()
	place({ 2, 5 })
	local win, log = vim.api.nvim_get_current_win(), {}
	honcho.menu("T", {
		{
			label = "More",
			items = {
				{
					label = "Wipe",
					confirm = true,
					action = function()
						log[#log + 1] = { where() }
					end,
				},
			},
		},
	})
	h.action(h.picker(1), "confirm")
	h.wait_for(function()
		local p = Snacks.picker.get()[1]
		return p and p.title == "More"
	end)
	h.action(h.picker(1), "confirm")
	h.wait_for(function()
		local p = Snacks.picker.get()[1]
		return p and p.title == "Wipe?"
	end)
	local dialog = h.picker(3)
	h.select(dialog, "Wipe")
	h.action(dialog, "confirm")
	h.wait_for(function()
		return #log == 1
	end)
	eq(log, { { win, 2, 5 } })
end

T["menu"]["leaves the focus where on_cancel and on_close put it"] = function()
	place({ 2, 5 })
	local origin = vim.api.nvim_get_current_win()
	vim.cmd("vsplit | enew")
	local other = vim.api.nvim_get_current_win()
	vim.api.nvim_set_current_win(origin)
	for _, hook in ipairs({ "on_cancel", "on_close" }) do
		vim.api.nvim_set_current_win(origin)
		with_menu({ { label = "a", action = noop } }, {
			[hook] = function()
				vim.api.nvim_set_current_win(other)
			end,
		}, function(p)
			p:close()
		end)
		eq(vim.api.nvim_get_current_win(), other)
	end
	vim.api.nvim_set_current_win(origin)
	honcho.choose("C", { { value = "a" } }, {
		on_cancel = function()
			vim.api.nvim_set_current_win(other)
		end,
	}, noop)
	h.picker(1):close()
	vim.wait(100)
	eq(vim.api.nvim_get_current_win(), other)
end

T["menu"]["gives the focus back on a cancelled confirmation"] = function()
	place({ 2, 5 })
	local win = vim.api.nvim_get_current_win()
	honcho.confirm({ title = "Sure?", on_confirm = noop })
	h.picker(2):close()
	vim.wait(100)
	eq({ where() }, { win, 2, 5 })
end

T["menu"]["gives the focus back after a choice"] = function()
	place({ 2, 5 })
	local win, seen = vim.api.nvim_get_current_win(), nil
	honcho.choose("C", { { value = "a" } }, {}, function()
		seen = { where() }
	end)
	h.action(h.picker(1), "confirm")
	h.wait_for(function()
		return seen ~= nil
	end)
	eq(seen, { win, 2, 5 })
end

T["menu"]["actions that open another honcho menu inherit the origin"] = function()
	place({ 2, 5 })
	local inner
	with_menu({
		{
			label = "a",
			action = function()
				inner = honcho.focus.capture()
			end,
		},
	}, {}, function(p)
		h.action(p, "confirm")
	end)
	eq({ inner.cursor, inner.mode }, { { 2, 5 }, "n" })
end

T["modes"] = MiniTest.new_set()

local child = MiniTest.new_child_neovim()

T["modes"]["Insert and Visual come back in a real session"] = MiniTest.new_set({
	hooks = {
		pre_case = function()
			child.restart({ "--headless", "--noplugin", "-u", "tests/minimal_init.lua" })
			child.lua([[
				_G.h = require("tests.helpers")
				_G.honcho = require("honcho")
				vim.api.nvim_buf_set_lines(0, 0, -1, false, { "hello world", "second line" })
			]])
		end,
		post_case = function()
			child.stop()
		end,
	},
})

local function child_menu(cancel)
	child.lua(([[
		_G.seen = nil
		honcho.menu("T", { { label = "a", action = function() _G.seen = { vim.fn.mode(), vim.api.nvim_win_get_cursor(0) } end } })
		local p = h.picker(1)
		if %s then p:close() else p:action("confirm") end
	]]):format(tostring(cancel)))
	vim.wait(300)
end

T["modes"]["Insert and Visual come back in a real session"]["Insert after cancel"] = function()
	child.lua("vim.api.nvim_win_set_cursor(0, { 2, 3 })")
	child.type_keys("i")
	eq(child.fn.mode(), "i")
	child_menu(true)
	eq(child.fn.mode(), "i")
	eq(child.api.nvim_win_get_cursor(0), { 2, 3 })
end

T["modes"]["Insert and Visual come back in a real session"]["Insert for the action"] = function()
	child.lua("vim.api.nvim_win_set_cursor(0, { 2, 3 })")
	child.type_keys("i")
	child_menu(false)
	eq(child.lua_get("_G.seen[2]"), { 2, 3 })
	eq(child.fn.mode(), "i")
end

T["modes"]["Insert and Visual come back in a real session"]["Visual after cancel"] = function()
	child.lua("vim.api.nvim_win_set_cursor(0, { 1, 1 })")
	child.type_keys("vll")
	eq(child.fn.mode(), "v")
	child_menu(true)
	eq(child.fn.mode(), "v")
	eq(child.lua_get("{ vim.fn.getpos('v')[3], vim.fn.getpos('.')[3] }"), { 2, 4 })
end

T["modes"]["Insert and Visual come back in a real session"]["Linewise Visual after cancel"] = function()
	child.type_keys("Vj")
	child_menu(true)
	eq(child.fn.mode(), "V")
	eq(child.lua_get("{ vim.fn.line('v'), vim.fn.line('.') }"), { 1, 2 })
end

return T
