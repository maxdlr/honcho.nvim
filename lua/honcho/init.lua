local choose = require("honcho.choose")
local config = require("honcho.config")
local confirm = require("honcho.confirm")
local menu = require("honcho.menu")

local M = {}

-- Bumped on breaking changes, so dependent plugins can check what they get.
M.api_version = 1

---@param opts? HonchoConfig|{}
function M.setup(opts)
	config.setup(opts)
end

M.menu = menu.open
M.confirm = confirm.open
M.choose = choose.open
M.separator = menu.separator

--- Returns a function that opens the menu, for keymaps and commands.
---@param title string
---@param items HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[]
---@param opts? HonchoPickerOpts
---@return fun(): snacks.Picker?
function M.picker(title, items, opts)
	return function()
		return menu.open(title, items, opts)
	end
end

return M
