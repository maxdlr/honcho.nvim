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
---@param choices HonchoChoice[]
---@param opts? HonchoChooseOpts
---@param on_done fun(values: any[]) Not called when cancelled.
---@return snacks.Picker?
function M.open(title, choices, opts, on_done)
	opts = opts or {}
	local err = validate.choices(choices)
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

	local rows, cursor = {}, nil
	for i, choice in ipairs(choices) do
		rows[i] = { idx = i, text = choice.label or choice.value, choice = choice, selectable = true }
		if not cursor and selected[choice.value] then
			cursor = i
		end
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

	---@type any[]?
	local values
	return core.open({
		title = title .. (opts.multi and "  <Tab> toggle · <CR> apply" or ""),
		rows = rows,
		format = format,
		opts = opts,
		source = "honcho_choose",
		cursor = not opts.multi and cursor or nil,
		on_show = function(p)
			if opts.multi then
				p.list:set_selected(vim.tbl_filter(function(row)
					return selected[row.choice.value]
				end, rows))
			end
		end,
		confirm = function(p, row)
			if opts.multi then
				local chosen = p:selected()
				-- Nothing toggled, not even a preselection: take the row under the cursor.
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
		on_close = function()
			if values then
				on_done(values)
			else
				core.call(opts.on_cancel)
			end
			core.call(opts.on_close)
		end,
	})
end

return M
