local M = {}

---@class HonchoContext
---@field buf integer
---@field win integer
---@field mode string `vim.fn.mode()` when the menu was opened
---@field range? { [1]: integer, [2]: integer } First and last line of the visual selection.

---@return HonchoContext
function M.capture()
	local mode = vim.fn.mode()
	local ctx = {
		buf = vim.api.nvim_get_current_buf(),
		win = vim.api.nvim_get_current_win(),
		mode = mode,
	}
	if mode == "v" or mode == "V" or mode == "\22" then
		local from, to = vim.fn.line("v"), vim.fn.line(".")
		ctx.range = { math.min(from, to), math.max(from, to) }
	end
	return ctx
end

return M
