local config = require("honcho.config")
local focus = require("honcho.focus")
local highlight = require("honcho.highlight")

local M = {}

local NS = vim.api.nvim_create_namespace("honcho_float")

---@alias HonchoFloatChunk { [1]: string, [2]?: string } Text and highlight group.
---@alias HonchoFloatLine string|HonchoFloatChunk[]

---@class HonchoFloatOpts
---@field border_color? HonchoColor
---@field width? integer Fixed width; by default it fits the content, up to `advanced.float.max_width`.
---@field filetype? string For example `markdown`.
---@field on_close? fun() After the float closed and the focus came back.
---@field keys? table<string, fun(handle: HonchoFloat)|string> Extra buffer-local normal mode maps.

---@class HonchoFloat
---@field win integer
---@field buf integer
---@field close fun() Closes the float and gives the focus back. Does nothing when it is already closed.
---@field set_lines fun(lines: HonchoFloatLine[]) Replaces the content, for text that arrives later.
---@field is_open fun(): boolean

---@param lines HonchoFloatLine[]
---@return string[] text
---@return { [1]: integer, [2]: integer, [3]: integer, [4]: string }[] marks `{ line, from, to, group }`
local function split(lines)
	local text, marks = {}, {}
	for _, line in ipairs(lines) do
		if type(line) == "string" then
			vim.list_extend(text, vim.split(line, "\n", { plain = true }))
		else
			local parts, col = {}, 0
			for _, chunk in ipairs(line) do
				parts[#parts + 1] = chunk[1]
				if chunk[2] then
					marks[#marks + 1] = { #text, col, col + #chunk[1], chunk[2] }
				end
				col = col + #chunk[1]
			end
			text[#text + 1] = table.concat(parts)
		end
	end
	return text, marks
end

---@param text string[]
---@param title string
---@param fixed? integer
---@return vim.api.keyset.win_config
local function geometry(text, title, fixed)
	local cfg = config.options.advanced.float
	local widest = vim.fn.strdisplaywidth(title) + 2
	for _, line in ipairs(text) do
		widest = math.max(widest, vim.fn.strdisplaywidth(line))
	end
	local max_width = math.max(20, math.floor(vim.o.columns * cfg.max_width))
	local width = math.min(fixed or (widest + 2), max_width)
	local rows = 0
	for _, line in ipairs(text) do
		rows = rows + math.max(1, math.ceil(vim.fn.strdisplaywidth(line) / width))
	end
	local height = math.max(1, math.min(rows, math.floor(vim.o.lines * cfg.max_height)))
	return {
		relative = "editor",
		width = width,
		height = height,
		row = math.max(0, math.floor((vim.o.lines - height - 2) / 2)),
		col = math.max(0, math.floor((vim.o.columns - width - 2) / 2)),
	}
end

---Opens a centered, read-only, scrollable window sized to its content. `q` and `<Esc>` close it and give the
---focus back to where it was (window, cursor, mode).
---@param title string
---@param lines HonchoFloatLine[] Strings, or lists of `{ text, group }` chunks.
---@param opts? HonchoFloatOpts
---@return HonchoFloat
function M.open(title, lines, opts)
	opts = opts or {}
	local origin = focus.capture()
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].filetype = opts.filetype or ""

	---@param content HonchoFloatLine[]
	local function render(content)
		local text, marks = split(content)
		vim.bo[buf].modifiable = true
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
		vim.bo[buf].modifiable = false
		vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
		for _, mark in ipairs(marks) do
			vim.api.nvim_buf_set_extmark(buf, NS, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
		end
		return text
	end

	local text = render(lines)
	local win_config = vim.tbl_extend("force", geometry(text, title, opts.width), {
		style = "minimal",
		border = "rounded",
		title = " " .. title .. " ",
		title_pos = "center",
	})
	local win = vim.api.nvim_open_win(buf, true, win_config)
	vim.wo[win].wrap = true
	vim.wo[win].linebreak = true
	local winhighlight = highlight.border(opts.border_color)
	if winhighlight then
		vim.wo[win].winhighlight = winhighlight
	end
	if vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then
		vim.cmd.stopinsert()
	end

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		focus.restore(origin)
		if opts.on_close then
			opts.on_close()
		end
	end

	---@type HonchoFloat
	local handle = { win = win, buf = buf }
	function handle.is_open()
		return not finished and vim.api.nvim_win_is_valid(win)
	end
	function handle.close()
		if finished then
			return
		end
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
		finish()
	end
	function handle.set_lines(content)
		if not handle.is_open() then
			return
		end
		local new_text = render(content)
		local geo = geometry(new_text, title, opts.width)
		vim.api.nvim_win_set_config(win, { relative = "editor", width = geo.width, height = geo.height, row = geo.row, col = geo.col })
	end

	vim.api.nvim_create_autocmd("WinClosed", {
		pattern = tostring(win),
		once = true,
		callback = function()
			vim.schedule(finish)
		end,
	})

	local function map(lhs, rhs)
		vim.keymap.set("n", lhs, function()
			if type(rhs) == "function" then
				rhs(handle)
			else
				vim.cmd(rhs)
			end
		end, { buffer = buf, nowait = true, silent = true })
	end
	map("q", handle.close)
	map("<Esc>", handle.close)
	for lhs, rhs in pairs(opts.keys or {}) do
		map(lhs, rhs)
	end
	return handle
end

return M
