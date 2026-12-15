local config = require("honcho.config")
local core = require("honcho.core")
local highlight = require("honcho.highlight")
local notify = require("honcho.notify").notify
local validate = require("honcho.validate")

local M = {}

---@class HonchoChoice
---@field value any
---@field label? string Defaults to `value`.
---@field icon? string
---@field color? HonchoColor Shown as a colored dot.
---@field desc? string

---@class HonchoChooseOpts: HonchoPickerOpts
---@field multi? boolean <Tab> toggles, <CR> applies the toggled set.
---@field selected? any[] Values that start selected; in single mode the cursor starts on the first.

---@class HonchoChoiceRow: HonchoRow
---@field choice HonchoChoice

---@param title string
---@param choices HonchoChoice[]|fun(done: fun(choices: HonchoChoice[])) A function is async: it calls `done` later.
---@param opts? HonchoChooseOpts
---@param on_done fun(values: any[]) Not called when cancelled.
---@return snacks.Picker?
function M.open(title, choices, opts, on_done)
	opts = opts or {}
	local async = type(choices) == "function"
	local err = (not async and validate.choices(choices) or nil)
		or validate.picker_opts(opts)
		or (type(on_done) ~= "function" and "on_done must be a function" or nil)
	if err then
		notify("Config Error", ("%s: %s"):format(title, err), vim.log.levels.ERROR)
		return nil
	end

	local selected = {}
	for _, value in ipairs(opts.selected or {}) do
		selected[value] = true
	end

	---@param list HonchoChoice[]
	---@return HonchoChoiceRow[] rows
	---@return integer? cursor
	local function build(list)
		local rows, cursor = {}, nil
		for i, choice in ipairs(list) do
			rows[i] = { idx = i, text = choice.label or choice.value, choice = choice, selectable = true }
			if not cursor and selected[choice.value] then
				cursor = i
			end
		end
		return rows, cursor
	end

	local function format(row)
		local choice = row.choice
		local chunks = {}
		if choice.color then
			chunks[#chunks + 1] = { "● ", highlight.group(choice.color) }
		end
		if choice.icon then
			chunks[#chunks + 1] = { choice.icon .. "  " }
		end
		chunks[#chunks + 1] = { choice.label or choice.value, selected[choice.value] and "Bold" or nil }
		if choice.desc then
			chunks[#chunks + 1] = { "  " .. choice.desc, highlight.group(config.options.colors.desc) }
		end
		return chunks
	end

	local rows, cursor = build(async and {} or choices)
	local base = title .. (opts.multi and "  <Tab> toggle · <CR> apply" or "")

	---@param p snacks.Picker
	local function retitle(p)
		if opts.multi then
			core.set_title(p, ("%s · %d selected"):format(base, #p:selected()))
		end
	end

	--- Toggling actions of Snacks, followed by the update of the count in the title.
	local actions = {}
	if opts.multi then
		for _, name in ipairs({ "select_and_next", "select_and_prev", "select_all" }) do
			actions[name] = function(p)
				require("snacks").picker.actions[name](p)
				retitle(p)
			end
		end
	end

	---@type any[]?
	local values
	---@type HonchoPickerSpec
	local spec = {
		title = base,
		rows = rows,
		format = format,
		opts = opts,
		source = "honcho_choose",
		cursor = not opts.multi and cursor or nil,
		live = async,
		actions = actions,
		on_show = function(p)
			if opts.multi then
				p.list:set_selected(vim.tbl_filter(function(row)
					return selected[row.choice.value]
				end, rows))
				retitle(p)
			end
		end,
		confirm = function(p, row)
			if opts.multi then
				local chosen = p:selected()
				--- Nothing toggled, not even a preselection: take the row under the cursor.
				if #chosen == 0 and next(selected) == nil and row then
					chosen = { row }
				end
				values = vim.tbl_map(function(r)
					return r.choice.value
				end, chosen)
			elseif row then
				values = { row.choice.value }
			else
				return
			end
			p:close()
		end,
		on_close = function(settle)
			if values then
				settle()
				on_done(values)
				core.call(opts.on_close)
			else
				core.cancel(settle, opts.on_cancel, opts.on_close)
			end
		end,
	}
	if opts.multi and not async then
		spec.title = ("%s · %d selected"):format(base, #vim.tbl_filter(function(row)
			return selected[row.choice.value]
		end, rows))
	end

	local picker = core.open(spec)
	if not picker or not async then
		return picker
	end

	local filled
	local function fill(list)
		if filled or picker.closed then
			return
		end
		filled = true
		local problem = validate.choices(list)
		if problem then
			notify("Config Error", ("%s: %s"):format(title, problem), vim.log.levels.ERROR)
			picker:close()
			return
		end
		core.stop_spin(picker)
		local new_cursor
		rows, new_cursor = build(list)
		spec.rows, spec.cursor = rows, not opts.multi and new_cursor or nil
		core.refresh(picker, spec)
		if opts.multi then
			picker.list:set_selected(vim.tbl_filter(function(row)
				return selected[row.choice.value]
			end, rows))
			retitle(picker)
		end
	end
	local ok, problem = pcall(choices, fill)
	if not ok then
		notify("Config Error", ("%s: %s"):format(title, problem), vim.log.levels.ERROR)
		picker:close()
		return nil
	end
	if not filled then
		core.spin(picker)
	end
	return picker
end

return M
