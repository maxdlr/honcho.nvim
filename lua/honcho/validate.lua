local M = {}

--- Snacks' list-window keys and the submenu "back" key: a shortcut would shadow them.
local RESERVED_KEYS = { h = true, j = true, k = true, i = true, q = true, g = true, G = true, z = true, ["/"] = true, ["?"] = true }

M.RESERVED_KEYS = RESERVED_KEYS

local function is_list(value)
	return type(value) == "table" and vim.islist(value)
end

local function optional(value, ...)
	if value == nil then
		return true
	end
	local kind = type(value)
	for _, allowed in ipairs({ ... }) do
		if kind == allowed then
			return true
		end
	end
	return false
end

---@param confirm any
---@return boolean
local function valid_confirm(confirm)
	if type(confirm) ~= "table" then
		return optional(confirm, "boolean", "string")
	end
	return optional(confirm.title, "string")
		and optional(confirm.label, "string")
		and optional(confirm.color, "string")
		and (confirm.lines == nil or is_list(confirm.lines))
end

---@param item any
---@param where string
---@param keys table<string, string>
---@return string?
local function check_item(item, where, keys)
	if type(item) ~= "table" then
		return where .. " must be a table"
	end
	if type(item.label) ~= "string" then
		return where .. ".label must be a string (positional entries are not supported)"
	end
	if item.copy ~= nil then
		if not optional(item.copy, "string", "function") then
			return where .. ".copy must be a string or a function returning one"
		end
		if item.action ~= nil or item.items ~= nil then
			return where .. ".copy cannot be combined with `action` or `items`"
		end
	end
	local has_action = item.action ~= nil
	if item.copy == nil and has_action == (item.items ~= nil) then
		return where .. " needs exactly one of `action` (function, vim command or false) and `items`"
	end
	if has_action and not (type(item.action) == "function" or type(item.action) == "string" or item.action == false) then
		return where .. ".action must be a function, a vim command string, or false"
	end
	if not optional(item.items, "table", "function") then
		return where .. ".items must be a list or a function returning one"
	end
	for _, field in ipairs({ "icon", "color", "icon_color", "hint" }) do
		if not optional(item[field], "string") then
			return ("%s.%s must be a string"):format(where, field)
		end
	end
	if type(item.desc) == "table" then
		if not is_list(item.desc) then
			return where .. ".desc must be a string or a list of { text, color? } chunks"
		end
		for j, chunk in ipairs(item.desc) do
			if type(chunk) ~= "table" or type(chunk[1]) ~= "string" or not optional(chunk[2], "string") then
				return ("%s.desc[%d] must be { text, color? } with strings"):format(where, j)
			end
		end
	elseif not optional(item.desc, "string") then
		return where .. ".desc must be a string or a list of { text, color? } chunks"
	end
	if not optional(item.enabled, "boolean", "function") then
		return where .. ".enabled must be a boolean or a function"
	end
	if not optional(item.disabled, "boolean", "string", "function") then
		return where .. ".disabled must be a boolean, a reason string or a function"
	end
	if not valid_confirm(item.confirm) then
		return where .. ".confirm must be true, a title string or { title?, lines?, label?, color? }"
	end
	if item.key ~= nil then
		if type(item.key) ~= "string" or vim.fn.strchars(item.key) ~= 1 then
			return where .. ".key must be a single character"
		end
		if RESERVED_KEYS[item.key] then
			return ("%s.key %q is reserved for navigation"):format(where, item.key)
		end
		if keys[item.key] then
			return ("%s.key %q is already used by %s"):format(where, item.key, keys[item.key])
		end
		keys[item.key] = where
	end
end

---@param items any
---@return string?
function M.items(items)
	if not is_list(items) then
		return "items must be a list"
	end
	local keys = {}
	for i, item in ipairs(items) do
		local err = check_item(item, ("items[%d]"):format(i), keys)
		if err then
			return err
		end
	end
end

---@param opts any
---@return string?
function M.picker_opts(opts)
	if type(opts) ~= "table" then
		return "opts must be a table"
	end
	if not optional(opts.border_color, "string") then
		return "opts.border_color must be a string"
	end
	if not optional(opts.preview, "function") then
		return "opts.preview must be a function"
	end
	if opts.width ~= nil and not (type(opts.width) == "number" and opts.width > 0) then
		return "opts.width must be a positive number"
	end
	for _, field in ipairs({ "on_cancel", "on_close" }) do
		if not optional(opts[field], "function") then
			return ("opts.%s must be a function"):format(field)
		end
	end
	if not optional(opts.focus, "number", "function") then
		return "opts.focus must be an index or a function"
	end
	if not optional(opts.remember, "boolean", "string") then
		return "opts.remember must be true or a string"
	end
	if not optional(opts.auto_keys, "boolean") then
		return "opts.auto_keys must be a boolean"
	end
	if not optional(opts.source, "string") then
		return "opts.source must be a string"
	end
	if not optional(opts.snacks, "table") then
		return "opts.snacks must be a table"
	end
end

---@param choices any
---@return string?
function M.choices(choices)
	if not is_list(choices) then
		return "choices must be a list"
	end
	for i, choice in ipairs(choices) do
		local where = ("choices[%d]"):format(i)
		if type(choice) ~= "table" then
			return where .. " must be a table"
		end
		if choice.value == nil then
			return where .. ".value is required"
		end
		for _, field in ipairs({ "label", "icon", "color", "desc" }) do
			if not optional(choice[field], "string") then
				return ("%s.%s must be a string"):format(where, field)
			end
		end
		if choice.label == nil and type(choice.value) ~= "string" then
			return where .. ".label is required when value is not a string"
		end
	end
end

---@param spec any
---@return string?
function M.confirm(spec)
	if type(spec) ~= "table" then
		return "confirm spec must be a table"
	end
	if type(spec.title) ~= "string" then
		return "confirm.title must be a string"
	end
	if type(spec.on_confirm) ~= "function" then
		return "confirm.on_confirm must be a function"
	end
	if spec.lines ~= nil and not is_list(spec.lines) then
		return "confirm.lines must be a list of strings"
	end
	for _, field in ipairs({ "label", "icon", "color", "border_color" }) do
		if not optional(spec[field], "string") then
			return ("confirm.%s must be a string"):format(field)
		end
	end
	for _, field in ipairs({ "on_cancel", "on_close" }) do
		if not optional(spec[field], "function") then
			return ("confirm.%s must be a function"):format(field)
		end
	end
end

return M
