local config = require("honcho.config")

local M = {}

---Palette names that resolve to a group linked to the theme, unless the user gives their own value.
---@type table<string, string>
local BUILTIN = {
	accent = "HonchoAccent",
	info = "HonchoInfo",
	success = "HonchoSuccess",
	warning = "HonchoWarning",
	danger = "HonchoDanger",
	muted = "HonchoMuted",
}

---@type table<string, string>
local LINKS = {
	HonchoAccent = "Function",
	HonchoInfo = "DiagnosticInfo",
	HonchoSuccess = "DiagnosticOk",
	HonchoWarning = "DiagnosticWarn",
	HonchoDanger = "DiagnosticError",
	HonchoMuted = "Comment",
}

---@type table<string, string>
local fg_groups = {}

---Creates the palette groups and the rule group. `default = true` keeps what a colorscheme or the user defined.
function M.setup()
	for group, link in pairs(LINKS) do
		vim.api.nvim_set_hl(0, group, { link = link, default = true })
	end
	local comment = vim.api.nvim_get_hl(0, { name = "Comment", link = false })
	vim.api.nvim_set_hl(0, "HonchoRule", { fg = comment.fg, ctermfg = comment.ctermfg, italic = false, default = true })
end

---`:colorscheme` runs `:hi clear`, which deletes our groups: recreate them and forget the hex groups so they
---come back on next use.
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("HonchoHighlight", { clear = true }),
	callback = function()
		fg_groups = {}
		M.setup()
	end,
})

M.setup()

---@param value string
---@return boolean
function M.is_hex(value)
	return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
end

---@param hex string
---@return string group
local function fg_group(hex)
	local group = fg_groups[hex]
	if not group then
		group = "HonchoColor" .. hex:gsub("^#", ""):upper()
		vim.api.nvim_set_hl(0, group, { fg = hex })
		fg_groups[hex] = group
	end
	return group
end

---@param color? HonchoColor
---@param fallback? HonchoColor
---@return string group
function M.group(color, fallback)
	color = color or fallback
	if not color then
		return "Normal"
	end
	local mapped = config.options.palette[color]
	if mapped ~= nil then
		if BUILTIN[color] and mapped == config.defaults.palette[color] then
			return BUILTIN[color]
		end
		color = mapped
	end
	if M.is_hex(color) then
		return fg_group(color)
	end
	return color
end

---Group of separators and headings. A `colors.neutral` the user changed wins over it.
---@return string group
function M.rule()
	local neutral = config.options.colors.neutral
	if neutral == config.defaults.colors.neutral then
		return "HonchoRule"
	end
	return M.group(neutral)
end

---@param color? HonchoColor
---@return string? winhighlight nil when the colorscheme's border should be kept
function M.border(color)
	color = color or config.options.colors.border
	if not color then
		return nil
	end
	local group = M.group(color)
	return ("FloatBorder:%s,FloatTitle:%s"):format(group, group)
end

return M
