local M = {}

---@alias HonchoHealthStatus "ok"|"warn"|"error"|"info"

---@class HonchoHealthItem
---@field status HonchoHealthStatus
---@field message string

M.has_module = function(name)
	return (pcall(require, name))
end

---@param items HonchoHealthItem[]
---@param status HonchoHealthStatus
---@param message string
local function add(items, status, message)
	table.insert(items, { status = status, message = message })
end

---@param items HonchoHealthItem[]
local function check_neovim(items)
	if vim.fn.has("nvim-0.10") == 1 then
		local v = vim.version()
		add(items, "ok", string.format("Neovim %d.%d.%d (>= 0.10 required)", v.major, v.minor, v.patch))
	else
		add(items, "error", "Neovim >= 0.10 is required")
	end
end

---@param items HonchoHealthItem[]
local function check_snacks(items)
	if not M.has_module("snacks") then
		add(items, "error", "snacks.nvim not found (required: every menu is a Snacks picker)")
		return
	end
	add(items, "ok", "snacks.nvim found")
	if require("snacks").picker == nil then
		add(items, "error", "snacks.nvim has no `picker` module: enable it in the Snacks setup")
	end
end

---@param items HonchoHealthItem[]
local function check_config(items)
	local options = require("honcho.config").options
	local problems = {}
	local focus = options.confirm.focus
	if focus ~= "cancel" and focus ~= "confirm" then
		table.insert(problems, "confirm.focus must be \"cancel\" or \"confirm\"")
	end
	local layout = options.advanced.layout
	for _, field in ipairs({ "padding_x", "padding_y", "min_width" }) do
		if type(layout[field]) ~= "number" then
			table.insert(problems, "advanced.layout." .. field .. " must be a number")
		end
	end
	if type(layout.max_height) ~= "number" or layout.max_height <= 0 or layout.max_height > 1 then
		table.insert(problems, "advanced.layout.max_height must be a fraction in ]0, 1]")
	end
	if type(options.separator.char) ~= "string" or type(options.separator.width) ~= "number" then
		table.insert(problems, "separator.char must be a string and separator.width a number")
	end
	if #problems == 0 then
		add(items, "ok", "configuration is valid")
		return
	end
	for _, problem in ipairs(problems) do
		add(items, "error", problem)
	end
end

---@return HonchoHealthItem[]
function M.collect()
	local items = {}
	check_neovim(items)
	check_snacks(items)
	check_config(items)
	add(items, "info", "API version " .. require("honcho").api_version)
	return items
end

function M.check()
	vim.health.start("honcho")
	for _, item in ipairs(M.collect()) do
		vim.health[item.status](item.message)
	end
end

return M
