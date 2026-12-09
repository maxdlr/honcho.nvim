local config = require("honcho.config")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({ hooks = { post_case = config.setup } })

T["follows the colorscheme by default"] = function()
	eq(config.options.colors.fg, "Normal")
	eq(config.options.colors.border, nil)
end

T["merges overrides"] = function()
	config.setup({ colors = { fg = "#123456" }, palette = { brand = "#abcdef" } })
	eq(config.options.colors.fg, "#123456")
	eq(config.options.colors.neutral, "Comment")
	eq(config.options.palette.brand, "#abcdef")
	eq(config.options.palette.danger, "#F85149")
end

T["starts from defaults on each call"] = function()
	config.setup({ colors = { fg = "#123456" } })
	config.setup({ colors = { neutral = "#abcdef" } })
	eq(config.options.colors.fg, "Normal")
	eq(config.options.colors.neutral, "#abcdef")
end

T["setup through the public module"] = function()
	require("honcho").setup({ advanced = { layout = { padding_x = 2 } } })
	eq(config.options.advanced.layout.padding_x, 2)
	eq(config.options.advanced.layout.padding_y, 3)
end

return T
