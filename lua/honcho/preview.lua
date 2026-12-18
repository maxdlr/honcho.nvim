local highlight = require("honcho.highlight")

local M = {}

local MAX_LINES = 12

---@class HonchoPreview
---@field buf integer
---@field win? integer
---@field picker snacks.Picker
---@field render fun(row: HonchoRow): string[]?
---@field border? HonchoColor

---@param preview HonchoPreview
local function hide(preview)
	if preview.win and vim.api.nvim_win_is_valid(preview.win) then
		vim.api.nvim_win_close(preview.win, true)
	end
	preview.win = nil
end

---Shows what `render` makes of `row` in a float under the picker, in a window nothing can enter. Lines past the
---room left show as a faint `+K more`.
---@param preview HonchoPreview
---@param row? HonchoRow
local function update(preview, row)
	local picker = preview.picker
	local root = picker.layout and picker.layout.root
	local lines = row and preview.render(row) or nil
	if picker.closed or not root or not root:valid() or not lines or #lines == 0 then
		return hide(preview)
	end
	local at = vim.api.nvim_win_get_config(root.win)
	local top = at.row + at.height + 2
	local room = math.min(MAX_LINES, vim.o.lines - top - 3)
	if room < 1 then
		return hide(preview)
	end
	local more = #lines - room
	local shown = vim.list_slice(lines, 1, math.min(#lines, room))
	if more > 0 then
		shown[room] = ("+%d more"):format(more + 1)
	end
	vim.api.nvim_buf_set_lines(preview.buf, 0, -1, false, shown)
	vim.api.nvim_buf_clear_namespace(preview.buf, M.ns, 0, -1)
	if more > 0 then
		vim.api.nvim_buf_set_extmark(preview.buf, M.ns, room - 1, 0, { line_hl_group = "Comment" })
	end
	local cfg = {
		relative = "editor",
		row = top,
		col = at.col,
		width = at.width,
		height = #shown,
		style = "minimal",
		border = "rounded",
		focusable = false,
		zindex = (at.zindex or 50) + 1,
	}
	if preview.win and vim.api.nvim_win_is_valid(preview.win) then
		vim.api.nvim_win_set_config(preview.win, cfg)
		return
	end
	preview.win = vim.api.nvim_open_win(preview.buf, false, cfg)
	vim.wo[preview.win].winhighlight = highlight.border(preview.border) or ""
	vim.wo[preview.win].wrap = false
end

M.ns = vim.api.nvim_create_namespace("honcho_preview")

---@param picker snacks.Picker
---@param render fun(row: HonchoRow): string[]?
---@param border? HonchoColor
---@return { update: fun(row?: HonchoRow), close: fun() }
function M.attach(picker, render, border)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].filetype = "honcho_preview"
	---@type HonchoPreview
	local preview = { buf = buf, picker = picker, render = render, border = border }
	return {
		update = function(row)
			update(preview, row)
		end,
		close = function()
			hide(preview)
			if vim.api.nvim_buf_is_valid(buf) then
				vim.api.nvim_buf_delete(buf, { force = true })
			end
		end,
	}
end

return M
