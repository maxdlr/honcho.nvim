local highlight = require("honcho.highlight")
local eq = MiniTest.expect.equality

local function fg(group)
	return vim.api.nvim_get_hl(0, { name = group }).fg
end

local T = MiniTest.new_set()

T["fg_group"] = MiniTest.new_set()

T["fg_group"]["creates a group with the color"] = function()
	local group = highlight.fg_group("#ff8800")
	eq(group, "HonchoColorFF8800")
	eq(fg(group), 0xff8800)
end

T["fg_group"]["recreates groups after a colorscheme change"] = function()
	local group = highlight.fg_group("#00ff00")
	vim.cmd("hi clear")
	vim.api.nvim_exec_autocmds("ColorScheme", {})
	eq(fg(group), nil)
	highlight.fg_group("#00ff00")
	eq(fg(group), 0x00ff00)
end

T["override_border"] = MiniTest.new_set()

T["override_border"]["sets and restores colors"] = function()
	vim.api.nvim_set_hl(0, "FloatBorder", { fg = 0x111111, bg = 0x222222 })
	local restore = highlight.override_border("#7aa2f7")
	eq(vim.api.nvim_get_hl(0, { name = "FloatBorder" }), { fg = 0x7aa2f7 })
	restore()
	eq(vim.api.nvim_get_hl(0, { name = "FloatBorder" }), { fg = 0x111111, bg = 0x222222 })
end

T["override_border"]["restores links as links"] = function()
	vim.api.nvim_set_hl(0, "FloatTitle", { link = "Title" })
	local restore = highlight.override_border("#7aa2f7")
	restore()
	eq(vim.api.nvim_get_hl(0, { name = "FloatTitle" }), { link = "Title" })
end

return T
