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

T["group"]["creates a hex group once, however often it is asked for"] = function()
	local real, calls = vim.api.nvim_set_hl, 0
	vim.api.nvim_set_hl = function(...)
		calls = calls + 1
		return real(...)
	end
	for _ = 1, 50 do
		highlight.group("#a1b2c3")
		highlight.group("danger")
		highlight.rule()
	end
	vim.api.nvim_set_hl = real
	eq(calls, 1)
end

T["palette"] = MiniTest.new_set()

local PALETTE = {
	accent = { "HonchoAccent", "Function" },
	info = { "HonchoInfo", "DiagnosticInfo" },
	success = { "HonchoSuccess", "DiagnosticOk" },
	warning = { "HonchoWarning", "DiagnosticWarn" },
	danger = { "HonchoDanger", "DiagnosticError" },
	muted = { "HonchoMuted", "Comment" },
}

T["palette"]["names resolve to groups linked to the theme"] = function()
	for name, pair in pairs(PALETTE) do
		eq(highlight.group(name), pair[1])
		local hl = vim.api.nvim_get_hl(0, { name = pair[1] })
		eq(hl.link, pair[2])
		eq(hl.default, true)
	end
end

T["palette"]["a user value still overrides"] = function()
	config.setup({ palette = { danger = "#010203", info = "Title" } })
	eq(highlight.group("danger"), "HonchoColor010203")
	eq(highlight.group("info"), "Title")
	eq(highlight.group("success"), "HonchoSuccess")
end

T["palette"]["does not replace what a colorscheme defined"] = function()
	vim.api.nvim_set_hl(0, "HonchoWarning", { fg = 0x123456 })
	highlight.setup()
	eq(fg("HonchoWarning"), 0x123456)
	vim.cmd("hi clear HonchoWarning")
	highlight.setup()
end

T["palette"]["are recreated after a colorscheme change"] = function()
	vim.cmd("hi clear")
	vim.api.nvim_exec_autocmds("ColorScheme", {})
	eq(vim.api.nvim_get_hl(0, { name = "HonchoDanger" }).link, "DiagnosticError")
	eq(vim.api.nvim_get_hl(0, { name = "HonchoRule" }).default, true)
end

T["rule"] = MiniTest.new_set()

T["rule"]["is the foreground of Comment, not italic"] = function()
	vim.api.nvim_set_hl(0, "Comment", { fg = 0x778899, italic = true })
	vim.cmd("hi clear HonchoRule")
	highlight.setup()
	local hl = vim.api.nvim_get_hl(0, { name = "HonchoRule" })
	eq({ hl.fg, hl.italic, hl.default }, { 0x778899, nil, true })
	eq(highlight.rule(), "HonchoRule")
end

T["rule"]["yields to a neutral color the user set"] = function()
	config.setup({ colors = { neutral = "#040506" } })
	eq(highlight.rule(), "HonchoColor040506")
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
