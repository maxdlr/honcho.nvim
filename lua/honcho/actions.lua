local context = require("honcho.context")
local menu = require("honcho.menu")
local notify = require("honcho.notify").notify

local M = {}

---@class HonchoAction
---@field id string
---@field label string
---@field icon? string
---@field color? HonchoColor
---@field desc? string
---@field run fun(ctx: HonchoContext)
---@field enabled? boolean|fun(ctx: HonchoContext): boolean
---@field disabled? boolean|string|fun(ctx: HonchoContext): boolean|string|nil

---@class HonchoActionsSpec
---@field namespace string Prefix of the `<Plug>(<namespace>-<id>)` maps.
---@field actions HonchoAction[]
---@field modes? string[] Modes of the `<Plug>` maps and of `apply_keys`. Default `{ "n", "x" }`.

---@class HonchoGroup
---@field group string Name shown in the separator; `""` for a plain rule.
---@field [integer] string Action ids.

---@class HonchoActions
---@field plug fun(id: string): string The `<Plug>(<namespace>-<id>)` lhs.
---@field get fun(id: string): HonchoAction?
---@field keys table<string, string> Key bound to each action id by the last `apply_keys`.
---@field apply_keys fun(buf: integer, user_keys: table<string, string|false>)
---@field menu fun(title: string, ids: (string|HonchoGroup)[], opts?: HonchoPickerOpts): snacks.Picker?

---@param spec any
---@return string?
local function check(spec)
	if type(spec) ~= "table" then
		return "spec must be a table"
	end
	if type(spec.namespace) ~= "string" or not spec.namespace:match("^[%w_%-]+$") then
		return "spec.namespace must be a non-empty string of letters, digits, `_` and `-`"
	end
	if type(spec.actions) ~= "table" or not vim.islist(spec.actions) then
		return "spec.actions must be a list"
	end
	local seen = {}
	for i, action in ipairs(spec.actions) do
		local where = ("actions[%d]"):format(i)
		if type(action) ~= "table" then
			return where .. " must be a table"
		end
		if type(action.id) ~= "string" or not action.id:match("^[%w_%-]+$") then
			return where .. ".id must be a non-empty string of letters, digits, `_` and `-`"
		end
		if seen[action.id] then
			return ("%s.id %q is used twice"):format(where, action.id)
		end
		seen[action.id] = true
		if type(action.label) ~= "string" then
			return where .. ".label must be a string"
		end
		if type(action.run) ~= "function" then
			return where .. ".run must be a function"
		end
	end
end

---Declares the actions of a plugin once: `<Plug>` maps, user keys and menus are built from the same list.
---@param spec HonchoActionsSpec
---@return HonchoActions?
function M.new(spec)
	local err = check(spec)
	if err then
		notify("Config Error", "actions: " .. err, vim.log.levels.ERROR)
		return nil
	end
	local modes = spec.modes or { "n", "x" }
	local by_id = {}
	for _, action in ipairs(spec.actions) do
		by_id[action.id] = action
	end

	---@type HonchoActions
	local registry = { keys = {} }

	function registry.plug(id)
		return ("<Plug>(%s-%s)"):format(spec.namespace, id)
	end

	function registry.get(id)
		return by_id[id]
	end

	for _, action in ipairs(spec.actions) do
		vim.keymap.set(modes, registry.plug(action.id), function()
			action.run(context.capture())
		end, { desc = action.label })
	end

	function registry.apply_keys(buf, user_keys)
		for id, lhs in pairs(user_keys or {}) do
			if by_id[id] and type(lhs) == "string" then
				vim.keymap.set(modes, lhs, registry.plug(id), { buffer = buf, remap = true, desc = by_id[id].label })
				registry.keys[id] = lhs
			elseif by_id[id] then
				registry.keys[id] = nil
			end
		end
	end

	---@param id string
	---@param ctx HonchoContext
	---@return HonchoItem
	local function item(id, ctx)
		local action = by_id[id]
		return {
			label = action.label,
			icon = action.icon,
			color = action.color,
			desc = action.desc,
			enabled = action.enabled,
			disabled = action.disabled,
			hint = registry.keys[id],
			action = function()
				action.run(ctx)
			end,
		}
	end

	function registry.menu(title, ids, opts)
		for _, entry in ipairs(ids) do
			for _, id in ipairs(type(entry) == "string" and { entry } or entry) do
				if not by_id[id] then
					notify("Config Error", ("%s: unknown action %q"):format(title, id), vim.log.levels.ERROR)
					return nil
				end
			end
		end
		return menu.open(title, function(ctx)
			local items = {}
			for _, entry in ipairs(ids) do
				if type(entry) == "string" then
					items[#items + 1] = item(entry, ctx)
				else
					items[#items + 1] = menu.separator(entry.group ~= "" and entry.group or nil)
					for _, id in ipairs(entry) do
						items[#items + 1] = item(id, ctx)
					end
				end
			end
			return items
		end, opts)
	end

	return registry
end

return M
