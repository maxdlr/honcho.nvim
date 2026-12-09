local config = require("honcho.config")
local layout = require("honcho.layout")
local navigation = require("honcho.navigation")
local notify = require("honcho.notify").notify

local M = {}

---@class HonchoRow: snacks.picker.Item
---@field selectable boolean false keeps the cursor off the row and ignores confirming it

---@param p snacks.Picker
local function is_selectable(p)
	return function(idx)
		local row = p.list:get(idx)
		return row ~= nil and row.selectable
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

-- Covers what the move actions don't: the first row, the mouse, gg/G.
---@param p snacks.Picker
local function leave_unselectable(p)
	local target = navigation.nearest_selectable(p.list:count(), is_selectable(p), p.list.cursor)
	if target and target ~= p.list.cursor then
		p.list:view(target)
	end
end

---@param fn? fun()
function M.call(fn)
	if fn then
		fn()
	end
end

---@class HonchoPickerSpec
---@field title string
---@field rows HonchoRow[]
---@field format fun(row: HonchoRow): snacks.picker.Highlight[]
---@field opts HonchoPickerOpts
---@field source string Used when `opts.source` is not set.
---@field cursor? integer Row the cursor starts on.
---@field confirm fun(p: snacks.Picker, row?: HonchoRow)
---@field on_close fun() Runs once the picker is gone, whatever happened.
---@field actions? table<string, fun(p: snacks.Picker)>
---@field input_keys? table
---@field list_keys? table
---@field focus_list? boolean
---@field on_show? fun(p: snacks.Picker)

---@param spec HonchoPickerSpec
---@return snacks.Picker?
function M.open(spec)
	local has_snacks, snacks = pcall(require, "snacks")
	if not has_snacks then
		notify("Missing Dependency", "snacks.nvim is required: install folke/snacks.nvim", vim.log.levels.ERROR)
		return nil
	end

	local texts = {}
	for i, row in ipairs(spec.rows) do
		texts[i] = layout.text(spec.format(row))
	end

	local picker_opts = {
		source = spec.opts.source or spec.source,
		title = spec.title,
		items = spec.rows,
		format = spec.format,
		-- On close, Snacks focuses its "main" window, which by default skips non-file
		-- buffers: the action would then run in some other window.
		main = { current = true },
		layout = layout.fit(spec.title, texts, { width = spec.opts.width, border = spec.opts.border_color }),
		sort = { fields = { "score:desc", "idx" } },
		focus = spec.focus_list and "list" or "input",
		actions = vim.tbl_extend("force", { list_down = move(1), list_up = move(-1) }, spec.actions or {}),
		win = {
			input = { keys = spec.input_keys },
			-- Line numbers would count separators as choices.
			list = { keys = spec.list_keys, wo = { number = false, relativenumber = false } },
		},
		on_show = function(p)
			if spec.cursor then
				p.list:view(spec.cursor)
			end
			if spec.on_show then
				spec.on_show(p)
			end
		end,
		on_change = function(p, row)
			if row and not row.selectable then
				leave_unselectable(p)
			end
		end,
		confirm = spec.confirm,
		-- Scheduled: Snacks is still tearing down and restoring focus when on_close fires.
		on_close = function()
			vim.schedule(spec.on_close)
		end,
	}
	picker_opts = vim.tbl_deep_extend("force", picker_opts, config.options.advanced.snacks, spec.opts.snacks or {})
	return snacks.picker(picker_opts)
end

return M
