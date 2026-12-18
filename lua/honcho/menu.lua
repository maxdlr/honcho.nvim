local config = require("honcho.config")
local context = require("honcho.context")
local core = require("honcho.core")
local float = require("honcho.float")
local highlight = require("honcho.highlight")
local notify = require("honcho.notify").notify
local validate = require("honcho.validate")

local M = {}

---@class HonchoItem
---@field label string
---@field action? fun()|string|false A function, a vim command, or `false` for a separator/heading row.
---@field items? HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[]|fun(ctx: HonchoContext, done: fun(items: HonchoItem[])) Opens a submenu instead of running an action. A function with two parameters is async: it calls `done` later.
---@field copy? string|fun(ctx: HonchoContext): string Instead of `action`: copies the text to `+` and `"`.
---@field hint? string Faint, right-aligned text, such as the key bound to the action.
---@field icon? string
---@field color? HonchoColor Icon and label color.
---@field icon_color? HonchoColor Color of the icon alone; the label keeps `color`.
---@field desc? string|HonchoChunk[] Shown dimmed after the label; chunks are drawn each in its own color.
---@field key? string Shortcut: pressing it in the menu runs the item.
---@field enabled? boolean|fun(ctx: HonchoContext): boolean false hides the item.
---@field disabled? boolean|string|fun(ctx: HonchoContext): boolean|string|nil Shows the item grayed out and unselectable; a string is shown as the reason.
---@field confirm? boolean|string|HonchoItemConfirm Asks before running the action; a string is the dialog title.

---@class HonchoChunk
---@field [1] string text
---@field [2]? HonchoColor color, by default the description color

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
---@field remember? boolean|string The cursor starts on the item used last in this menu; a string is the memory key, `true` uses the title.
---@field preview? fun(row: HonchoRow): string[]? Lines shown in a float under the picker for the row under the cursor, updated as it moves; none: nothing shown.
---@field auto_keys? boolean Items without a `key` get the first free letter of their label.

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
---@field memo? string Key of the item remembered in this menu.
---The text of a description, chunks joined: what is searched, measured and shown whole on `K`.
---@param desc? string|HonchoChunk[]
---@return string?
local function desc_text(desc)
	if type(desc) ~= "table" then
		return desc
	end
	local parts = {}
	for _, chunk in ipairs(desc) do
		parts[#parts + 1] = chunk[1]
	end
	return table.concat(parts)
end

---@param value any
---@param ctx HonchoContext
local function resolve(value, ctx)
	if type(value) == "function" then
		return value(ctx)
	end
	return value
end

---A function of two parameters, `fun(ctx, done)`, fills the menu later.
---@param fn any
---@return boolean
local function is_async(fn)
	return type(fn) == "function" and debug.getinfo(fn, "u").nparams >= 2
end

---Called without arguments, so `action = gitsigns.stage_hunk` style references don't
---receive anything in their own optional parameters.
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
				--- Empty text keeps headings out of filtered results.
				text = heading and "" or (entry.label .. " " .. (desc_text(entry.desc) or "")),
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

---@param text string
---@param width integer
---@return string
local function cut(text, width)
	if vim.fn.strdisplaywidth(text) <= width then
		return text
	end
	if width <= 3 then
		return ("..."):sub(1, math.max(width, 0))
	end
	local chars = vim.fn.strchars(text)
	while chars > 0 and vim.fn.strdisplaywidth(vim.fn.strcharpart(text, 0, chars)) > width - 3 do
		chars = chars - 1
	end
	return vim.fn.strcharpart(text, 0, chars) .. "..."
end

---Cuts chunks to a display width, the `...` ending the last one kept.
---@param chunks HonchoChunk[]
---@param width integer
---@return HonchoChunk[]
local function cut_chunks(chunks, width)
	local total = 0
	for _, chunk in ipairs(chunks) do
		total = total + vim.fn.strdisplaywidth(chunk[1])
	end
	if total <= width then
		return chunks
	end
	local out, left = {}, width - 3
	for _, chunk in ipairs(chunks) do
		local size = vim.fn.strdisplaywidth(chunk[1])
		if size <= left then
			out[#out + 1] = chunk
			left = left - size
		else
			out[#out + 1] = { cut(chunk[1], left + 3):gsub("%.%.%.$", "") .. "...", chunk[2] }
			return out
		end
	end
	return out
end

---@class HonchoRowLayout Text of a row, cut and padded once for the whole menu.
---@field label string
---@field desc? string
---@field chunks? HonchoChunk[] the description as chunks, cut like `desc`
---@field pad integer Spaces between the label and its description.
---@field hint_pad integer

---Cuts what overflows and aligns the descriptions and the hints in one column each. Done once per menu: drawing
---a row only reads the result.
---@param rows HonchoMenuRow[]
---@param opts HonchoPickerOpts
---@param has_keys boolean
---@return table<HonchoItem, HonchoRowLayout>
local function layout_rows(rows, opts, has_keys)
	local icons = config.options.icons
	local max = (opts.width or (vim.o.columns - 4)) - config.options.advanced.layout.padding_x
	local width = vim.fn.strdisplaywidth
	local hint_w = 0
	for _, row in ipairs(rows) do
		hint_w = math.max(hint_w, width(row.entry.hint or ""))
	end
	local reserve = hint_w > 0 and hint_w + 2 or 0

	local info, widest = {}, 0
	for _, row in ipairs(rows) do
		if not row.heading then
			local entry = row.entry
			local prefix = (has_keys and 2 or 0) + (entry.icon and width(entry.icon) + 2 or 0)
			local suffix = entry.items and width(icons.submenu) + 2 or 0
			local label = cut(entry.label, math.max(max - prefix - suffix - reserve, 4))
			local chunks = type(row.reason) ~= "string" and type(entry.desc) == "table" and entry.desc or nil
			local desc = type(row.reason) == "string" and row.reason or desc_text(entry.desc)
			info[entry] = { label = label, desc = desc, chunks = chunks, pad = 0, hint_pad = 0, col = prefix + width(label), suffix = suffix }
			if desc then
				widest = math.max(widest, info[entry].col)
			end
		end
	end

	local longest = 0
	for _, item in pairs(info) do
		if item.desc then
			item.pad = widest - item.col
			local room = max - item.suffix - reserve - widest - 2
			if room >= 3 then
				item.desc = cut(item.desc, room)
				item.chunks = item.chunks and cut_chunks(item.chunks, room) or nil
			else
				item.desc, item.chunks = nil, nil
			end
			item.col = item.desc and widest + 2 + width(item.desc) or item.col
		end
		longest = math.max(longest, item.col + item.suffix)
	end
	for _, row in ipairs(rows) do
		local item = info[row.entry]
		if item then
			item.hint_pad = longest - (item.col + item.suffix) + 2 + hint_w - width(row.entry.hint or "")
		end
	end
	return info
end

---@param rows HonchoMenuRow[]
---@param opts? HonchoPickerOpts
---@return fun(row: HonchoMenuRow): snacks.picker.Highlight[]
function M.formatter(rows, opts)
	local has_keys = false
	for _, row in ipairs(rows) do
		has_keys = has_keys or row.entry.key ~= nil
	end
	local info = layout_rows(rows, opts or {}, has_keys)

	return function(row)
		local entry = row.entry
		local colors = config.options.colors
		if row.heading then
			return { { entry.label, highlight.rule() } }
		end

		local item = info[entry] or { label = entry.label, desc = desc_text(entry.desc), pad = 0, hint_pad = 0 }
		local hl = row.reason and highlight.group(colors.neutral) or highlight.group(entry.color, colors.fg)
		local chunks = {}
		if has_keys then
			chunks[#chunks + 1] = { (entry.key or " ") .. " ", highlight.group(colors.key) }
		end
		if entry.icon then
			local icon_hl = not row.reason and entry.icon_color and highlight.group(entry.icon_color) or hl
			chunks[#chunks + 1] = { entry.icon .. "  ", icon_hl }
		end
		chunks[#chunks + 1] = { item.label, hl }
		if item.desc then
			local desc_hl = highlight.group(colors.desc)
			if item.chunks then
				chunks[#chunks + 1] = { (" "):rep(item.pad) .. "  ", desc_hl }
				for _, piece in ipairs(item.chunks) do
					chunks[#chunks + 1] = { piece[1], piece[2] and highlight.group(piece[2]) or desc_hl }
				end
			else
				chunks[#chunks + 1] = { (" "):rep(item.pad) .. "  " .. item.desc, desc_hl }
			end
		end
		if entry.items then
			chunks[#chunks + 1] = { "  " .. config.options.icons.submenu, hl }
		end
		if entry.hint then
			chunks[#chunks + 1] = { (" "):rep(item.hint_pad) .. entry.hint, highlight.group(colors.desc) }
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

---Last item picked in each menu, by memory key. In memory only.
---@type table<string, string>
local remembered = {}

---@param rows HonchoMenuRow[]
---@param memo? string
---@return integer?
local function remembered_cursor(rows, memo)
	local label = memo and remembered[memo]
	if not label then
		return nil
	end
	for pos, row in ipairs(rows) do
		if row.selectable and row.entry.label == label then
			return pos
		end
	end
end

---@param text string
---@return string
local function shorten(text)
	text = text:gsub("%s+", " ")
	return vim.fn.strchars(text) > 60 and (vim.fn.strcharpart(text, 0, 57) .. "...") or text
end

---Turns `copy` into an action, in a copy of the item.
---@param entry HonchoItem
---@param ctx HonchoContext
---@return HonchoItem
local function with_copy(entry, ctx)
	local source = entry.copy
	return vim.tbl_extend("force", vim.tbl_extend("force", {}, entry, { copy = false }), {
		action = function()
			local text = type(source) == "function" and source(ctx) or source
			if type(text) ~= "string" or text == "" then
				return
			end
			vim.fn.setreg('"', text)
			pcall(vim.fn.setreg, "+", text)
			notify("Copied", shorten(text), vim.log.levels.INFO)
		end,
	})
end

---Gives each selectable item without a key the first free letter of its label.
---@param rows HonchoMenuRow[]
---@param entries HonchoItem[]
local function assign_keys(rows, entries)
	local used = {}
	for _, entry in ipairs(entries) do
		if entry.key then
			used[entry.key] = true
		end
	end
	for _, row in ipairs(rows) do
		if row.selectable and not row.entry.key then
			for letter in row.entry.label:gmatch("%a") do
				letter = letter:lower()
				if not used[letter] and not validate.RESERVED_KEYS[letter] then
					used[letter] = true
					row.entry = vim.tbl_extend("force", row.entry, { key = letter })
					break
				end
			end
		end
	end
end

---@param entries HonchoItem[]
---@param state HonchoMenuState
---@return HonchoMenuRow[]
local function build_rows(entries, state)
	local items = vim.tbl_map(function(entry)
		return entry.copy ~= nil and with_copy(entry, state.ctx) or entry
	end, entries)
	local rows = M.rows(items, state.ctx)
	if state.opts.auto_keys then
		assign_keys(rows, items)
	end
	return rows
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

---Opens the full label and description of the row under the cursor.
---@param row? HonchoMenuRow
local function inspect(row)
	if not row or row.heading then
		return
	end
	local lines = { row.entry.label }
	local desc = type(row.reason) == "string" and row.reason or desc_text(row.entry.desc)
	if desc then
		lines[#lines + 1] = ""
		lines[#lines + 1] = desc
	end
	float.open(row.entry.label, lines, { border_color = row.entry.color })
end

---@param state HonchoMenuState
---@return snacks.Picker?
open = function(state)
	local opts = state.opts
	local async = is_async(state.items)
	local entries = {}
	local err = validate.picker_opts(opts)
	if not err and not async then
		entries = resolve(state.items, state.ctx)
		err = validate.items(entries)
	end
	if err then
		notify("Config Error", ("%s: %s"):format(state.title, err), vim.log.levels.ERROR)
		return nil
	end

	local memo = state.memo or (opts.remember and (type(opts.remember) == "string" and opts.remember or state.title)) or nil
	local rows = build_rows(entries, state)
	---@type fun()?
	local after

	---@param p snacks.Picker
	---@param row? HonchoMenuRow
	local function pick(p, row)
		if not row or not row.selectable then
			return
		end
		local entry = row.entry
		if memo then
			remembered[memo] = entry.label
		end
		if entry.items then
			local child_opts = vim.deepcopy(opts)
			child_opts.focus = nil
			local child_memo = memo and (memo .. "/" .. entry.label) or nil
			after = function()
				open({
					title = entry.label,
					items = entry.items,
					opts = child_opts,
					ctx = state.ctx,
					parent = state,
					memo = child_memo,
				})
			end
		elseif entry.confirm then
			after = function()
				ask_then_run(entry, state)
			end
		else
			after = function(settle)
				settle()
				M.run(entry.action)
				core.call(opts.on_close)
			end
		end
		p:close()
	end

	local actions, list_keys, input_keys = {}, {}, {}
	local has_keys = false
	---@param list HonchoMenuRow[]
	local function bind_keys(list)
		for pos, row in ipairs(list) do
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
	end
	bind_keys(rows)

	actions.honcho_inspect = function(p)
		inspect(p:current())
	end
	list_keys.K = { "honcho_inspect", mode = "n" }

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

	---@type HonchoPickerSpec
	local spec = {
		title = state.title,
		rows = rows,
		format = M.formatter(rows, opts),
		opts = opts,
		source = "honcho_menu",
		cursor = cursor_for(rows, opts.focus) or (not opts.focus and remembered_cursor(rows, memo)) or nil,
		confirm = pick,
		live = async,
		on_close = function(settle)
			if after then
				after(settle)
			else
				core.cancel(settle, opts.on_cancel, opts.on_close)
			end
		end,
		actions = actions,
		input_keys = input_keys,
		list_keys = list_keys,
		focus_list = has_keys,
	}

	if not async then
		return core.open(spec)
	end

	local picker, filled
	---@param items HonchoItem[]
	local function fill(items)
		if filled or picker.closed then
			return
		end
		filled = true
		local problem = validate.items(items)
		if problem then
			notify("Config Error", ("%s: %s"):format(state.title, problem), vim.log.levels.ERROR)
			picker:close()
			return
		end
		core.stop_spin(picker)
		local list = build_rows(items, state)
		spec.rows, spec.format = list, M.formatter(list, opts)
		spec.cursor = cursor_for(list, opts.focus) or (not opts.focus and remembered_cursor(list, memo)) or nil
		core.refresh(picker, spec)
		for _, row in ipairs(list) do
			if row.entry.key and row.selectable then
				has_keys = true
				vim.keymap.set("n", row.entry.key, function()
					pick(picker, row)
				end, { buffer = picker.list.win.buf, nowait = true, silent = true })
			end
		end
		if has_keys then
			picker.list.win:focus()
		end
	end

	picker = core.open(spec)
	if not picker then
		return nil
	end
	local ok, problem = pcall(state.items, state.ctx, fill)
	if not ok then
		notify("Config Error", ("%s: %s"):format(state.title, problem), vim.log.levels.ERROR)
		picker:close()
		return nil
	end
	if not filled then
		core.spin(picker)
	end
	return picker
end

---@param title string
---@param items HonchoItem[]|fun(ctx: HonchoContext): HonchoItem[]
---@param opts? HonchoPickerOpts
---@return snacks.Picker?
function M.open(title, items, opts)
	return open({ title = title, items = items, opts = opts or {}, ctx = context.capture() })
end

return M
