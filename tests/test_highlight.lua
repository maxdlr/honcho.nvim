local config = require("honcho.config")
local highlight = require("honcho.highlight")
local eq = MiniTest.expect.equality

local function fg(group)
	return vim.api.nvim_get_hl(0, { name = group }).fg
end

local T = MiniTest.new_set({ hooks = { post_case = config.setup } })

T["group"] = MiniTest.new_set()

T["group"]["creates a group for a hex color"] = function()
	eq(highlight.group("#ff8800"), "HonchoColorFF8800")
	eq(fg("HonchoColorFF8800"), 0xff8800)
end

T["group"]["resolves palette names"] = function()
	config.setup({ palette = { brand = "#010203" } })
	eq(fg(highlight.group("brand")), 0x010203)
end

T["group"]["passes highlight groups through"] = function()
	eq(highlight.group("Comment"), "Comment")
end

T["group"]["uses the fallback, then Normal"] = function()
	eq(highlight.group(nil, "Title"), "Title")
	eq(highlight.group(nil), "Normal")
end

T["group"]["recreates groups after a colorscheme change"] = function()
	local group = highlight.group("#00ff00")
	vim.cmd("hi clear")
	vim.api.nvim_exec_autocmds("ColorScheme", {})
	eq(fg(group), nil)
	highlight.group("#00ff00")
	eq(fg(group), 0x00ff00)
end

T["border"] = MiniTest.new_set()

T["border"]["keeps the colorscheme's by default"] = function()
	eq(highlight.border(nil), nil)
end

T["border"]["uses the configured color"] = function()
	config.setup({ colors = { border = "Title" } })
	eq(highlight.border(nil), "FloatBorder:Title,FloatTitle:Title")
end

T["border"]["prefers the given color"] = function()
	config.setup({ colors = { border = "Title" } })
	eq(highlight.border("#123456"), "FloatBorder:HonchoColor123456,FloatTitle:HonchoColor123456")
end

return T
