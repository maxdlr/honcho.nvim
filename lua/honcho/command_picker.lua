local config = require("honcho.config")
local highlight = require("honcho.highlight")
local navigation = require("honcho.navigation")
local notify = require("honcho.notify").notify

local M = {}

---@class HonchoCommandDefinition
---@field label string
---@field action string|function|false A function to call, a vim command to run, or `false` for a separator.
---@field color? string Hex color (e.g. "#FF8800") for the label. Defaults to `defaults.color.fg`.
---@field description? string Shown dimmed after the label.
---@field icon? string Shown before the label.

---@class HonchoPickerOpts
---@field border_color? string Hex color for the border and title while the picker is open.
---@field width? integer Window width in columns. Defaults to the longest label plus padding.

---@class HonchoItem: snacks.picker.Item
---@field cmd HonchoCommandDefinition
---@field is_separator boolean

local function is_hex(value)
	return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
end

local function is_optional(value, kind)
	return value == nil or type(value) == kind
end

---@param commands HonchoCommandDefinition[]
---@param opts HonchoPickerOpts
---@return string? error
function M.validate(commands, opts)
	if type(commands) ~= "table" or not vim.islist(commands) then
		return "commands must be a list of entries"
	end
	for i, cmd in ipairs(commands) do
		local where = ("commands[%d]"):format(i)
		if type(cmd) ~= "table" then
			return where .. " must be a table"
		elseif type(cmd.label) ~= "string" then
			return where .. ".label must be a string (positional entries are not supported)"
		elseif not (type(cmd.action) == "function" or type(cmd.action) == "string" or cmd.action == false) then
			return where .. ".action must be a function, a vim command string, or false"
		elseif cmd.color ~= nil and not is_hex(cmd.color) then
			return where .. ".color must be a hex color like '#FF8800'"
		elseif not is_optional(cmd.description, "string") then
			return where .. ".description must be a string"
		elseif not is_optional(cmd.icon, "string") then
			return where .. ".icon must be a string"
		end
	end
	if opts.border_color ~= nil and not is_hex(opts.border_color) then
		return "opts.border_color must be a hex color like '#7aa2f7'"
	end
	if opts.width ~= nil and not (type(opts.width) == "number" and opts.width > 0) then
		return "opts.width must be a positive number"
	end
end

---@param commands HonchoCommandDefinition[]
---@return HonchoItem[]
function M.items(commands)
	local items = {}
	for i, cmd in ipairs(commands) do
		local is_separator = cmd.action == false
		items[i] = {
			idx = i,
			score = i,
			-- Empty text keeps separators out of filtered results.
			text = is_separator and "" or cmd.label,
			cmd = cmd,
			is_separator = is_separator,
		}
	end
	return items
end

---@param item HonchoItem
---@return snacks.picker.Highlight[]
function M.format(item)
	local cmd = item.cmd
	local colors = config.options.defaults.color
	local group = highlight.fg_group(cmd.color or (item.is_separator and colors.neutral or colors.fg))

	local row = {}
	if cmd.icon then
		row[#row + 1] = { cmd.icon .. " ", group }
	end
	row[#row + 1] = { cmd.label, group }
	if cmd.description then
		row[#row + 1] = { "  " .. cmd.description, "Comment" }
	end
	return row
end

---@param commands HonchoCommandDefinition[]
---@return integer
function M.width(commands)
	local longest = 0
	for _, cmd in ipairs(commands) do
		longest = math.max(longest, vim.fn.strdisplaywidth(cmd.label))
	end
	return longest + 2
end

---@param action string|function
function M.run(action)
	if type(action) == "function" then
		action()
	else
		vim.cmd(action)
	end
end

---@param p snacks.Picker
local function is_selectable(p)
	return function(idx)
		local item = p.list:get(idx)
		return item ~= nil and not item.is_separator
	end
end

---@param step 1|-1
local function move(step)
	---@param p snacks.Picker
	return function(p)
		local dir = p.list.reverse and -step or step
		local cursor = p.list.cursor
		for _ = 1, vim.v.count1 do
			cursor = navigation.next_selectable(p.list:count(), is_selectable(p), cursor, dir, p.resolved_layout.cycle)
				or cursor
		end
		p.list:view(cursor)
	end
end

---@param p snacks.Picker
local function leave_separator(p)
	local target = navigation.nearest_selectable(p.list:count(), is_selectable(p), p.list.cursor)
	if target and target ~= p.list.cursor then
		p.list:view(target)
	end
end

--- Returns a function that opens a Snacks picker over `commands`.
---@param title string
---@param commands HonchoCommandDefinition[]
---@param opts? HonchoPickerOpts
---@return fun()
function M.picker(title, commands, opts)
	opts = opts or {}
	return function()
		local err = M.validate(commands, opts)
		if err then
			notify("Config Error", err, vim.log.levels.ERROR)
			return
		end

		local has_snacks, snacks = pcall(require, "snacks")
		if not has_snacks then
			notify("Missing Dependency", "snacks.nvim is required: install folke/snacks.nvim", vim.log.levels.ERROR)
			return
		end

		local restore_border = opts.border_color and highlight.override_border(opts.border_color)
		local height = #commands + 2

		return snacks.picker({
			title = title,
			items = M.items(commands),
			layout = {
				preset = "select",
				layout = {
					width = opts.width or M.width(commands),
					min_width = 14,
					height = height,
					min_height = height,
				},
			},
			format = M.format,
			actions = {
				list_down = move(1),
				list_up = move(-1),
			},
			win = {
				list = {
					wo = {
						number = false,
						relativenumber = false,
					},
				},
			},
			on_change = function(p, item)
				if item and item.is_separator then
					leave_separator(p)
				end
			end,
			confirm = function(p, item)
				if not item or item.is_separator then
					return
				end
				p:close()
				M.run(item.cmd.action)
			end,
			on_close = restore_border or nil,
		})
	end
end

return M
