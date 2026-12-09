local config = require("honcho.config")
local core = require("honcho.core")
local menu = require("honcho.menu")
local notify = require("honcho.notify").notify
local validate = require("honcho.validate")

local M = {}

---@class HonchoConfirmSpec
---@field title string
---@field lines? string[] Shown above the buttons.
---@field label? string Confirm button label.
---@field icon? string Confirm button icon.
---@field color? HonchoColor Confirm button color.
---@field on_confirm fun()
---@field on_cancel? fun() Cancel picked or the dialog closed.
---@field on_close? fun() After either.
---@field border_color? HonchoColor

---@param spec HonchoConfirmSpec
---@return snacks.Picker?
function M.open(spec)
	local err = validate.confirm(spec)
	if err then
		notify("Config Error", err, vim.log.levels.ERROR)
		return nil
	end

	local cfg = config.options.confirm
	local icons = config.options.icons
	local items = {}
	for _, line in ipairs(spec.lines or {}) do
		items[#items + 1] = { label = line, action = false }
	end
	if #items > 0 then
		items[#items + 1] = menu.separator()
	end
	items[#items + 1] = {
		icon = icons.cancel,
		label = cfg.cancel,
		color = "muted",
		action = function()
			core.call(spec.on_cancel)
		end,
	}
	items[#items + 1] = {
		icon = spec.icon or icons.confirm,
		label = spec.label or cfg.label,
		color = spec.color or cfg.color,
		action = spec.on_confirm,
	}

	return menu.open(spec.title, items, {
		focus = cfg.focus == "cancel" and #items - 1 or #items,
		on_cancel = spec.on_cancel,
		on_close = spec.on_close,
		border_color = spec.border_color,
		source = "honcho_confirm",
	})
end

return M
