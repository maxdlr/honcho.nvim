local config = require("honcho.config")
local focus = require("honcho.focus")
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

--- Covers what the move actions don't: the first row, the mouse, gg/G.
---@param p snacks.Picker
local function leave_unselectable(p)
	local target = navigation.nearest_selectable(p.list:count(), is_selectable(p), p.list.cursor)
	if target and target ~= p.list.cursor then
		p.list:view(target)
	end
end

---Runs the hooks of a cancel, then gives the focus back, unless a hook moved it: the code that owns the hooks
---knows better where the focus belongs than the place the menu was opened from.
---@param settle fun()
---@param ... fun()? Hooks
function M.cancel(settle, ...)
	local win = vim.api.nvim_get_current_win()
	for _, hook in pairs({ ... }) do
		hook()
	end
	if vim.api.nvim_get_current_win() == win then
		settle()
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
---@field on_close fun(settle: fun()) Runs once the picker is gone, whatever happened. `settle` gives the focus back
---to where the picker was opened from: call it on a cancel and before an action, not between two menus.
---@field origin? HonchoFocus Where the focus is given back to; by default where it is when the picker opens.
---@field live? boolean Rows are read from `spec.rows` each time the picker finds, so `M.refresh` can replace them.
---@field actions? table<string, fun(p: snacks.Picker)>
---@field input_keys? table
---@field list_keys? table
---@field focus_list? boolean
---@field on_show? fun(p: snacks.Picker)

---@param spec HonchoPickerSpec
---@return snacks.picker.layout.Config
function M.fit(spec)
	local texts = {}
	for i, row in ipairs(spec.rows) do
		texts[i] = layout.text(spec.format(row))
	end
	return layout.fit(spec.title, texts, { width = spec.opts.width, border = spec.opts.border_color })
end

---Shows the new `spec.rows` of a live picker, and resizes it to them.
---@param p snacks.Picker
---@param spec HonchoPickerSpec
function M.refresh(p, spec)
	if p.closed then
		return
	end
	p.title = spec.title
	p.opts.layout = M.fit(spec)
	p:set_layout(require("snacks").picker.config.layout(p.opts))
	p:update_titles()
	--- Snacks learns the new height from a `WinResized` event, which comes after the cursor is moved.
	if p.list.win:win_valid() then
		p.list.state.height = vim.api.nvim_win_get_height(p.list.win.win)
	end
	p:find({
		on_done = function()
			if spec.cursor and not p.closed then
				p.list:view(spec.cursor)
			end
		end,
	})
end

---@param p snacks.Picker
---@param title string
function M.set_title(p, title)
	if not p.closed then
		p.title = title
		p:update_titles()
	end
end

local FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

---Running spinner timers by picker: the tests check that none outlives its picker.
---@type table<snacks.Picker, uv.uv_timer_t>
M.timers = setmetatable({}, { __mode = "k" })

---Animates the title of a picker until `M.stop_spin` or the close of the picker.
---@param p snacks.Picker
function M.spin(p)
	M.stop_spin(p)
	local timer = assert(vim.uv.new_timer())
	local base, frame = p.title, 0
	M.timers[p] = timer
	timer:start(
		0,
		100,
		vim.schedule_wrap(function()
			if p.closed or M.timers[p] ~= timer then
				return
			end
			frame = frame % #FRAMES + 1
			p.title = FRAMES[frame] .. " " .. base
			p:update_titles()
		end)
	)
end

---@param p snacks.Picker
---@param title? string Title put back.
function M.stop_spin(p, title)
	local timer = M.timers[p]
	if not timer then
		return
	end
	M.timers[p] = nil
	timer:stop()
	if not timer:is_closing() then
		timer:close()
	end
	if title then
		M.set_title(p, title)
	end
end

---@param spec HonchoPickerSpec
---@return snacks.Picker?
function M.open(spec)
	local has_snacks, snacks = pcall(require, "snacks")
	if not has_snacks then
		notify("Missing Dependency", "snacks.nvim is required: install folke/snacks.nvim", vim.log.levels.ERROR)
		return nil
	end

	local origin = spec.origin or focus.capture()
	---@type { update: fun(row?: HonchoRow), close: fun() }?
	local preview

	local picker_opts = {
		source = spec.opts.source or spec.source,
		title = spec.title,
		items = not spec.live and spec.rows or nil,
		finder = spec.live and function()
			return spec.rows
		end or nil,
		format = function(row)
			return spec.format(row)
		end,
		--- A live picker starts empty: Snacks would close it with a "no results" warning.
		show_empty = spec.live or nil,
		--- On close, Snacks focuses its "main" window, which by default skips non-file
		--- buffers: the action would then run in some other window.
		main = { current = true },
		layout = M.fit(spec),
		sort = { fields = { "score:desc", "idx" } },
		focus = spec.focus_list and "list" or "input",
		actions = vim.tbl_extend("force", { list_down = move(1), list_up = move(-1) }, spec.actions or {}),
		win = {
			input = { keys = spec.input_keys },
			--- Line numbers would count separators as choices.
			list = { keys = spec.list_keys, wo = { number = false, relativenumber = false } },
		},
		on_show = function(p)
			if spec.cursor then
				p.list:view(spec.cursor)
			end
			if spec.on_show then
				spec.on_show(p)
			end
			if spec.opts.preview then
				preview = require("honcho.preview").attach(p, spec.opts.preview, spec.opts.border_color)
				preview.update(p:current())
			end
		end,
		on_change = function(p, row)
			if preview and row and row.selectable then
				preview.update(row)
			end
			if row and not row.selectable then
				leave_unselectable(p)
			end
		end,
		confirm = spec.confirm,
		on_close = function(p)
			M.stop_spin(p)
			if preview then
				preview.close()
			end
			--- Scheduled: Snacks is still tearing down and restoring focus when on_close fires.
			vim.schedule(function()
				focus.act(origin, spec.on_close, function()
					focus.restore(origin)
				end)
			end)
		end,
	}
	picker_opts = vim.tbl_deep_extend("force", picker_opts, config.options.advanced.snacks, spec.opts.snacks or {})
	return snacks.picker(picker_opts)
end

return M
