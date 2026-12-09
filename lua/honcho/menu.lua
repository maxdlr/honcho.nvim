local config = require("honcho.config")
local context = require("honcho.context")
local core = require("honcho.core")
local highlight = require("honcho.highlight")
local notify = require("honcho.notify").notify
local validate = require("honcho.validate")

local M = {}

---@class HonchoItem
---@field label string
---@field action? fun()|string|false A function, a vim command, or `false` for a separator/heading row.
---@field items? HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[] Opens a submenu instead of running an action.
---@field icon? string
---@field color? HonchoColor Icon and label color.
---@field desc? string Shown dimmed after the label.
---@field key? string Shortcut: pressing it in the menu runs the item.
---@field enabled? boolean|fun(ctx: HonchoContext): boolean false hides the item.
---@field disabled? boolean|string|fun(ctx: HonchoContext): boolean|string|nil Shows the item grayed out and unselectable; a string is shown as the reason.
---@field confirm? boolean|string|HonchoItemConfirm Asks before running the action; a string is the dialog title.

---@class HonchoItemConfirm
---@field title? string
---@field lines? string[]
---@field label? string
---@field color? HonchoColor

---@class HonchoPickerOpts
---@field border_color? HonchoColor
---@field width? integer Fixed width; by default it fits the content.
---@field focus? integer|fun(item: HonchoItem): boolean The item the cursor starts on.
---@field on_cancel? fun() The menu was closed without picking anything.
---@field on_close? fun() After the action or the cancel, whatever happened.
---@field source? string Snacks source name, for Snacks' `sources` config and history.
---@field snacks? table Merged into the Snacks picker options.

---@class HonchoMenuRow: HonchoRow
---@field entry HonchoItem
---@field index integer Position in the items given, hidden ones included.
---@field heading boolean
---@field reason? string|true Why the item is disabled.

---@class HonchoMenuState
---@field title string
---@field items HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[]
---@field opts HonchoPickerOpts
---@field ctx HonchoContext
---@field parent? HonchoMenuState

local function resolve(value, ctx)
	if type(value) == "function" then
		return value(ctx)
	end
	return value
end

-- Called without arguments, so `action = gitsigns.stage_hunk` style references don't
-- receive anything in their own optional parameters.
---@param action fun()|string
function M.run(action)
	if type(action) == "function" then
		action()
	else
		vim.cmd(action)
	end
end

---@param name? string
---@return HonchoItem
function M.separator(name)
	local sep = config.options.separator
	local line = sep.char:rep(sep.width)
	return { label = name and (line .. " " .. name) or line, action = false }
end

---@param entries HonchoItem[]
---@param ctx HonchoContext
---@return HonchoMenuRow[]
function M.rows(entries, ctx)
	local rows = {}
	for i, entry in ipairs(entries) do
		if resolve(entry.enabled, ctx) ~= false then
			local heading = entry.action == false
			local reason = not heading and resolve(entry.disabled, ctx) or nil
			rows[#rows + 1] = {
				idx = #rows + 1,
				-- Empty text keeps headings out of filtered results.
				text = heading and "" or (entry.label .. " " .. (entry.desc or "")),
				entry = entry,
				index = i,
				heading = heading,
				reason = reason or nil,
				selectable = not heading and not reason,
			}
		end
	end
	return rows
end

---@param rows HonchoMenuRow[]
---@return fun(row: HonchoMenuRow): snacks.picker.Highlight[]
function M.formatter(rows)
	local has_keys = false
	for _, row in ipairs(rows) do
		has_keys = has_keys or row.entry.key ~= nil
	end

	return function(row)
		local entry = row.entry
		local colors = config.options.colors
		if row.heading then
			return { { entry.label, highlight.group(colors.neutral) } }
		end

		local hl = row.reason and highlight.group(colors.neutral) or highlight.group(entry.color, colors.fg)
		local chunks = {}
		if has_keys then
			chunks[#chunks + 1] = { (entry.key or " ") .. " ", highlight.group(colors.key) }
		end
		if entry.icon then
			chunks[#chunks + 1] = { entry.icon .. "  ", hl }
		end
		chunks[#chunks + 1] = { entry.label, hl }
		local desc = type(row.reason) == "string" and row.reason or entry.desc
		if desc then
			chunks[#chunks + 1] = { "  " .. desc, highlight.group(colors.desc) }
		end
		if entry.items then
			chunks[#chunks + 1] = { "  " .. config.options.icons.submenu, hl }
		end
		return chunks
	end
end

---@param rows HonchoMenuRow[]
---@param focus? integer|fun(item: HonchoItem): boolean
---@return integer?
local function cursor_for(rows, focus)
	if not focus then
		return nil
	end
	for pos, row in ipairs(rows) do
		if (type(focus) == "number" and row.index == focus) or (type(focus) == "function" and focus(row.entry)) then
			return pos
		end
	end
end

local open

---@param entry HonchoItem
---@param state HonchoMenuState
local function ask_then_run(entry, state)
	local spec = type(entry.confirm) == "table" and entry.confirm or {}
	require("honcho.confirm").open({
		title = spec.title or (type(entry.confirm) == "string" and entry.confirm) or (entry.label .. "?"),
		lines = spec.lines,
		label = spec.label or entry.label,
		icon = entry.icon,
		color = spec.color,
		border_color = state.opts.border_color,
		on_confirm = function()
			M.run(entry.action)
		end,
		on_cancel = state.opts.on_cancel,
		on_close = state.opts.on_close,
	})
end

---@param state HonchoMenuState
---@return snacks.Picker?
open = function(state)
	local entries = resolve(state.items, state.ctx)
	local err = validate.items(entries) or validate.picker_opts(state.opts)
	if err then
		notify("Config Error", ("%s: %s"):format(state.title, err), vim.log.levels.ERROR)
		return nil
	end

	local rows = M.rows(entries, state.ctx)
	local opts = state.opts
	---@type fun()?
	local after

	---@param p snacks.Picker
	---@param row? HonchoMenuRow
	local function pick(p, row)
		if not row or not row.selectable then
			return
		end
		local entry = row.entry
		if entry.items then
			local child_opts = vim.deepcopy(opts)
			child_opts.focus = nil
			after = function()
				open({ title = entry.label, items = entry.items, opts = child_opts, ctx = state.ctx, parent = state })
			end
		elseif entry.confirm then
			after = function()
				ask_then_run(entry, state)
			end
		else
			after = function()
				M.run(entry.action)
				core.call(opts.on_close)
			end
		end
		p:close()
	end

	local actions, list_keys, input_keys = {}, {}, {}
	local has_keys = false
	for pos, row in ipairs(rows) do
		local key = row.entry.key
		if key and row.selectable then
			has_keys = true
			local name = "honcho_key_" .. pos
			actions[name] = function(p)
				pick(p, row)
			end
			list_keys[key] = { name, mode = "n" }
		end
	end

	if state.parent then
		local function back(p)
			after = function()
				open(state.parent)
			end
			p:close()
		end
		actions.honcho_back = back
		actions.honcho_back_or_delete = function(p)
			if p.input:get() == "" then
				back(p)
			else
				vim.api.nvim_feedkeys(vim.keycode("<BS>"), "n", false)
			end
		end
		input_keys["<BS>"] = { "honcho_back_or_delete", mode = { "i", "n" } }
		list_keys["<BS>"] = { "honcho_back", mode = "n" }
		list_keys["h"] = { "honcho_back", mode = "n" }
	end

	return core.open({
		title = state.title,
		rows = rows,
		format = M.formatter(rows),
		opts = opts,
		source = "honcho_menu",
		cursor = cursor_for(rows, opts.focus),
		confirm = pick,
		on_close = function()
			if after then
				after()
			else
				core.call(opts.on_cancel)
				core.call(opts.on_close)
			end
		end,
		actions = actions,
		input_keys = input_keys,
		list_keys = list_keys,
		focus_list = has_keys,
	})
end

---@param title string
---@param items HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[]
---@param opts? HonchoPickerOpts
---@return snacks.Picker?
function M.open(title, items, opts)
	return open({ title = title, items = items, opts = opts or {}, ctx = context.capture() })
end

return M
