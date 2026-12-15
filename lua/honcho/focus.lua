local M = {}

---@class HonchoFocus Where the user was before a menu, a prompt or a float took the focus.
---@field win integer
---@field buf integer
---@field tick integer Changes of the buffer: the cursor is put back only if the text did not change.
---@field cursor integer[] `{row, col}`
---@field mode "n"|"i"|"v"|"V"|"\22"
---@field anchor? integer[] `{row, col}` where a Visual selection started.

---Set while an action runs: a menu or a float the action opens then remembers the place the first menu was
---opened from, not the place it left the focus in.
---@type HonchoFocus?
local inherited

---@return HonchoFocus
local function snapshot()
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local kind = vim.api.nvim_get_mode().mode:sub(1, 1)
	local focus = {
		win = win,
		buf = buf,
		tick = vim.api.nvim_buf_get_changedtick(buf),
		cursor = vim.api.nvim_win_get_cursor(win),
		mode = "n",
	}
	if kind == "i" or kind == "R" then
		focus.mode = "i"
	elseif kind == "v" or kind == "V" or kind == "\22" then
		focus.mode = kind
		local start = vim.fn.getpos("v")
		focus.anchor = { start[2], start[3] - 1 }
	end
	return focus
end

---Where the focus is now: window, buffer, cursor and mode (Visual with its selection). Inside an action of a
---honcho menu, where it was before that menu opened.
---@return HonchoFocus
function M.capture()
	return inherited or snapshot()
end

---@param win integer
---@param cursor integer[]
local function put_cursor(win, cursor)
	local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
	pcall(vim.api.nvim_win_set_cursor, win, { math.min(cursor[1], last), cursor[2] })
end

---Puts back the window and, if the text did not change, the cursor.
---@param focus HonchoFocus
---@return boolean ok False when the window is gone.
local function restore_place(focus)
	if not vim.api.nvim_win_is_valid(focus.win) then
		return false
	end
	if vim.api.nvim_get_current_win() ~= focus.win then
		vim.api.nvim_set_current_win(focus.win)
	end
	local same_buf = vim.api.nvim_win_get_buf(focus.win) == focus.buf
	if same_buf and vim.api.nvim_buf_get_changedtick(focus.buf) == focus.tick then
		put_cursor(focus.win, focus.cursor)
	end
	return true
end

---Puts back Insert or Visual mode in the current window, which must be the one captured.
---@param focus HonchoFocus
local function restore_mode(focus)
	if not vim.api.nvim_buf_is_valid(focus.buf) or vim.api.nvim_get_current_win() ~= focus.win then
		return
	end
	local now = vim.api.nvim_get_mode().mode:sub(1, 1)
	local unchanged = vim.api.nvim_buf_get_changedtick(focus.buf) == focus.tick
	if focus.mode == "i" then
		--- `:startinsert` does nothing while the mode still reads Insert, which is the case while the `stopinsert` of
		--- the picker is pending: try again once the main loop has applied it.
		local function start()
			if vim.api.nvim_win_is_valid(focus.win) and vim.api.nvim_get_current_win() == focus.win then
				if unchanged and vim.api.nvim_win_get_buf(focus.win) == focus.buf then
					put_cursor(focus.win, focus.cursor)
				end
				local line = vim.api.nvim_get_current_line()
				vim.cmd(focus.cursor[2] >= #line and "startinsert!" or "startinsert")
			end
		end
		start()
		vim.defer_fn(start, 10)
		return
	end
	if now == "i" then
		vim.cmd.stopinsert()
		vim.schedule(function()
			local same_buf = vim.api.nvim_win_is_valid(focus.win) and vim.api.nvim_win_get_buf(focus.win) == focus.buf
			if unchanged and same_buf then
				put_cursor(focus.win, focus.cursor)
			end
		end)
		return
	end
	if focus.mode ~= "n" and unchanged and focus.anchor then
		if now ~= "n" then
			vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
		end
		put_cursor(focus.win, focus.anchor)
		vim.cmd.normal({ args = { focus.mode }, bang = true })
		put_cursor(focus.win, focus.cursor)
	end
end

---Puts back the window, the cursor (only if the buffer did not change) and the mode.
---@param focus HonchoFocus
---@return boolean ok False when the window is gone.
function M.restore(focus)
	if not restore_place(focus) then
		return false
	end
	restore_mode(focus)
	return true
end

---Runs `fn` as the code that opened the menu would have: a menu or a float it opens remembers `origin`.
---@param origin HonchoFocus
---@param fn fun(...: any)
function M.act(origin, fn, ...)
	local previous = inherited
	inherited = origin
	local ok, err = pcall(fn, ...)
	inherited = previous
	if not ok then
		error(err, 0)
	end
end

return M
