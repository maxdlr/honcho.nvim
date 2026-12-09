---@class HonchoConfigColor
---@field fg string Label color for command entries.
---@field neutral string Label color for separators.

---@class HonchoConfigDefaults
---@field color HonchoConfigColor

---@class HonchoConfig
---@field defaults HonchoConfigDefaults

local M = {}

---@type HonchoConfig
local defaults = {
	defaults = {
		color = {
			fg = "#ffffff",
			neutral = "#555555",
		},
	},
}

---@type HonchoConfig
M.options = vim.deepcopy(defaults)

---@param opts? HonchoConfig
function M.setup(opts)
	M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

return M
