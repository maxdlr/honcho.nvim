local M = {}

---@param condition fun(): boolean
---@param timeout? integer
function M.wait_for(condition, timeout)
	return vim.wait(timeout or 1000, condition, 5)
end

---@param min_rows? integer
---@return snacks.Picker?
function M.picker(min_rows)
	local picker
	M.wait_for(function()
		picker = Snacks.picker.get()[1]
		return picker ~= nil and not picker.closed and picker.list:count() >= (min_rows or 1)
	end, 2000)
	if picker and not picker.closed then
		return picker
	end
end

function M.close_pickers()
	for _, picker in ipairs(Snacks and Snacks.picker.get() or {}) do
		picker:close()
	end
	vim.wait(30)
end

---@param picker snacks.Picker
---@param label string
function M.select(picker, label)
	for idx, row in ipairs(picker:items()) do
		if row.entry and row.entry.label == label or row.choice and (row.choice.label or row.choice.value) == label then
			picker.list:view(idx)
			return row
		end
	end
	error("no row " .. label)
end

---@param picker snacks.Picker
---@return string[]
function M.labels(picker)
	return vim.tbl_map(function(row)
		return row.entry.label
	end, picker:items())
end

---@param picker snacks.Picker
---@param cursor integer
function M.settle(picker, cursor)
	M.wait_for(function()
		return picker.list.cursor == cursor
	end, 500)
	return picker.list.cursor
end

---@param picker snacks.Picker
---@param action string
function M.action(picker, action)
	picker:action(action)
	vim.wait(30)
end

---@return { msg: string, level: integer, title: string? }[] notifications, fun() restore
function M.capture_notifications()
	local list = {}
	local real = vim.notify
	vim.notify = function(msg, level, opts)
		list[#list + 1] = { msg = msg, level = level, title = opts and opts.title }
	end
	return list, function()
		vim.notify = real
	end
end


---The fake clipboard of `tests/minimal_init.lua`.
M.clipboard = _G.HONCHO_TEST_CLIPBOARD

function M.reset_clipboard()
	M.clipboard.lines, M.clipboard.regtype = {}, "v"
end

M.noop = function() end

return M
