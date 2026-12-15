local config = require("honcho.config")
local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			vim.cmd("silent! only | enew!")
			vim.api.nvim_buf_set_lines(0, 0, -1, false, { "hello world", "second line", "third" })
		end,
		post_case = function()
			for _, win in ipairs(vim.api.nvim_list_wins()) do
				if vim.api.nvim_win_get_config(win).relative ~= "" then
					pcall(vim.api.nvim_win_close, win, true)
				end
			end
			config.setup()
		end,
	},
})

---@param buf integer
---@param lhs string
local function press(buf, lhs)
	vim.api.nvim_buf_call(buf, function()
		vim.fn.maparg(lhs, "n", false, true).callback()
	end)
end

T["opens a read-only float with the content"] = function()
	local f = honcho.float("Title", { "one", "two" })
	eq(vim.api.nvim_buf_get_lines(f.buf, 0, -1, false), { "one", "two" })
	eq(vim.bo[f.buf].modifiable, false)
	eq(vim.api.nvim_get_current_win(), f.win)
	eq(vim.api.nvim_win_get_config(f.win).relative, "editor")
	eq(f.is_open(), true)
end

T["sizes to the content and centers"] = function()
	local f = honcho.float("T", { string.rep("x", 30), "b" })
	local win_config = vim.api.nvim_win_get_config(f.win)
	eq({ win_config.width, win_config.height }, { 32, 2 })
	eq(win_config.col, math.floor((vim.o.columns - 32 - 2) / 2))
	eq(win_config.row, math.floor((vim.o.lines - 2 - 2) / 2))
end

T["caps width and height, and scrolls"] = function()
	local lines = {}
	for i = 1, 200 do
		lines[i] = string.rep("w", 300)
	end
	local f = honcho.float("T", lines)
	local win_config = vim.api.nvim_win_get_config(f.win)
	eq(win_config.width <= math.floor(vim.o.columns * 0.8), true)
	eq(win_config.height <= math.floor(vim.o.lines * 0.8), true)
	eq(vim.api.nvim_buf_line_count(f.buf), 200)
end

T["takes a fixed width, a filetype and a border color"] = function()
	local f = honcho.float("T", { "a" }, { width = 44, filetype = "markdown", border_color = "danger" })
	eq(vim.api.nvim_win_get_config(f.win).width, 44)
	eq(vim.bo[f.buf].filetype, "markdown")
	eq(vim.wo[f.win].winhighlight:match("FloatBorder:HonchoDanger") ~= nil, true)
end

T["highlights chunks"] = function()
	local f = honcho.float("T", { { { "ab", "Title" }, { "cd" } }, "plain" })
	eq(vim.api.nvim_buf_get_lines(f.buf, 0, -1, false), { "abcd", "plain" })
	local marks = vim.api.nvim_buf_get_extmarks(f.buf, vim.api.nvim_create_namespace("honcho_float"), 0, -1, { details = true })
	eq({ #marks, marks[1][4].hl_group, marks[1][4].end_col }, { 1, "Title", 2 })
end

T["closes with q and with Esc, and gives the focus back"] = function()
	for _, lhs in ipairs({ "q", "<Esc>" }) do
		vim.api.nvim_win_set_cursor(0, { 2, 4 })
		local win = vim.api.nvim_get_current_win()
		local closed = 0
		local f = honcho.float("T", { "a" }, {
			on_close = function()
				closed = closed + 1
			end,
		})
		press(f.buf, lhs)
		eq(f.is_open(), false)
		eq({ vim.api.nvim_get_current_win(), vim.api.nvim_win_get_cursor(0), closed }, { win, { 2, 4 }, 1 })
	end
end

T["restores a Visual selection"] = function()
	vim.api.nvim_win_set_cursor(0, { 1, 1 })
	vim.cmd.normal({ args = { "vll" }, bang = true })
	local f = honcho.float("T", { "a" })
	press(f.buf, "q")
	eq(vim.fn.mode(), "v")
	eq({ vim.fn.getpos("v")[3], vim.fn.getpos(".")[3] }, { 2, 4 })
	vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
end

T["close is idempotent and also runs when the window is closed otherwise"] = function()
	local closed = 0
	local f = honcho.float("T", { "a" }, {
		on_close = function()
			closed = closed + 1
		end,
	})
	vim.api.nvim_win_close(f.win, true)
	h.wait_for(function()
		return closed == 1
	end)
	f.close()
	f.close()
	vim.wait(30)
	eq(closed, 1)
end

T["set_lines replaces the content and resizes"] = function()
	local f = honcho.float("T", { "a" })
	f.set_lines({ "one", "two", "three", { { "four", "Title" } } })
	eq(vim.api.nvim_buf_get_lines(f.buf, 0, -1, false), { "one", "two", "three", "four" })
	eq(vim.api.nvim_win_get_config(f.win).height, 4)
	f.close()
	f.set_lines({ "ignored" })
end

T["maps extra keys"] = function()
	local got
	local f = honcho.float("T", { "a" }, {
		keys = {
			x = function(handle)
				got = handle
			end,
		},
	})
	press(f.buf, "x")
	eq(got, f)
end

T["Insert mode comes back in a real session"] = function()
	local child = MiniTest.new_child_neovim()
	child.restart({ "--headless", "--noplugin", "-u", "tests/minimal_init.lua" })
	child.lua([[
		_G.honcho = require("honcho")
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { "hello world", "second line" })
		vim.api.nvim_win_set_cursor(0, { 2, 3 })
	]])
	child.type_keys("i")
	child.lua("_G.f = honcho.float('T', { 'a' })")
	vim.wait(50)
	eq(child.fn.mode(), "n")
	child.type_keys("q")
	vim.wait(100)
	eq(child.fn.mode(), "i")
	eq(child.api.nvim_win_get_cursor(0), { 2, 3 })
	child.stop()
end

return T
