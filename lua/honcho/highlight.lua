local config = require("honcho.config")

local M = {}

---@type table<string, string>
local fg_groups = {}

-- `:colorscheme` runs `:hi clear`, which deletes our groups; forget them so
-- they get recreated on next use.
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("HonchoHighlight", { clear = true }),
	callback = function()
		fg_groups = {}
	end,
})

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
	color = config.options.palette[color] or color
	if M.is_hex(color) then
		return fg_group(color)
	end
	return color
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
