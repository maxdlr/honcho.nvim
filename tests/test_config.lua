local config = require("honcho.config")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({
	hooks = {
		post_case = function()
			config.setup()
		end,
	},
})

T["has defaults before setup"] = function()
	eq(config.options.defaults.color, { fg = "#ffffff", neutral = "#555555" })
end

T["merges overrides"] = function()
	config.setup({ defaults = { color = { fg = "#123456" } } })
	eq(config.options.defaults.color, { fg = "#123456", neutral = "#555555" })
end

T["starts from defaults on each call"] = function()
	config.setup({ defaults = { color = { fg = "#123456" } } })
	config.setup({ defaults = { color = { neutral = "#abcdef" } } })
	eq(config.options.defaults.color, { fg = "#ffffff", neutral = "#abcdef" })
end

T["setup through the public module"] = function()
	require("honcho").setup({ defaults = { color = { fg = "#000001" } } })
	eq(config.options.defaults.color.fg, "#000001")
end

return T
