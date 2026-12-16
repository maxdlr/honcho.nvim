local choose = require("honcho.choose")
local config = require("honcho.config")
local confirm = require("honcho.confirm")
local focus = require("honcho.focus")
local menu = require("honcho.menu")

local M = {}

--- Bumped on breaking changes, so dependent plugins can check what they get.
M.api_version = 1

---@param opts? HonchoConfig|{}
function M.setup(opts)
	config.setup(opts)
end

M.menu = menu.open
M.confirm = confirm.open
M.choose = choose.open
M.separator = menu.separator
M.float = function(title, lines, opts)
	return require("honcho.float").open(title, lines, opts)
end
M.actions = function(spec)
	return require("honcho.actions").new(spec)
end

---Gives back and takes the focus: window, buffer, cursor and mode (Insert, Visual with its selection).
---`restore` puts the cursor back only if the buffer did not change.
M.focus = { capture = focus.capture, restore = focus.restore }

---@type table<string, true>
local FEATURES = { focus = true, float = true, actions = true, copy = true, remember = true, auto_keys = true, async = true, desc_chunks = true }

---@param feature string 'focus', 'float', 'actions', 'copy', 'remember', 'auto_keys', 'async' or 'desc_chunks'
---@return boolean
function M.has(feature)
	return FEATURES[feature] == true
end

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
