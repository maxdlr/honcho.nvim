local h = require("tests.helpers")
local honcho = require("honcho")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({ hooks = { post_case = h.close_pickers } })

local choices = {
	{ value = "merge", desc = "keep history" },
	{ value = "squash", color = "#00ff00" },
	{ value = "rebase", label = "Rebase" },
}

local function run(opts, steps)
	local result
	honcho.choose("Method", choices, opts, function(values)
		result = values
	end)
	local p = h.picker(3)
	steps(p)
	h.wait_for(function()
		return result ~= nil
	end)
	return result
end

T["returns the row under the cursor"] = function()
	eq(
		run({}, function(p)
			h.select(p, "Rebase")
			h.action(p, "confirm")
		end),
		{ "rebase" }
	)
end

T["starts on the current value in single mode"] = function()
	honcho.choose("Method", choices, { selected = { "squash" } }, h.noop)
	local p = h.picker(3)
	eq(h.settle(p, 2), 2)
end

T["formats a colored dot, the label and the description"] = function()
	honcho.choose("Method", choices, { selected = { "merge" } }, h.noop)
	local p = h.picker(3)
	local rows = p:items()
	eq(p.opts.format(rows[1]), { { "merge", "Bold" }, { "  keep history", "Comment" } })
	eq(p.opts.format(rows[2]), { { "● ", "HonchoColor00FF00" }, { "squash" } })
end

T["multi preselects and applies toggles"] = function()
	eq(
		run({ multi = true, selected = { "merge" } }, function(p)
			vim.wait(30)
			h.select(p, "squash")
			h.action(p, "select_and_next")
			h.action(p, "confirm")
		end),
		{ "merge", "squash" }
	)
end

T["multi returns nothing when every preselection is untoggled"] = function()
	eq(
		run({ multi = true, selected = { "merge" } }, function(p)
			vim.wait(30)
			h.select(p, "merge")
			h.action(p, "select_and_next")
			h.action(p, "confirm")
		end),
		{}
	)
end

T["multi takes the cursor row when nothing was selected"] = function()
	eq(
		run({ multi = true }, function(p)
			h.select(p, "squash")
			h.action(p, "confirm")
		end),
		{ "squash" }
	)
end

T["cancelling calls on_cancel and on_close, never on_done"] = function()
	local log = {}
	honcho.choose("Method", choices, {
		on_cancel = function()
			log[#log + 1] = "cancel"
		end,
		on_close = function()
			log[#log + 1] = "close"
		end,
	}, function()
		log[#log + 1] = "done"
	end)
	h.picker(3):close()
	h.wait_for(function()
		return #log == 2
	end)
	eq(log, { "cancel", "close" })
end

local function previews()
	local found = {}
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local cfg = vim.api.nvim_win_get_config(win)
		if cfg.relative ~= "" and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "honcho_preview" then
			found[#found + 1] = win
		end
	end
	return found
end

local function preview_text(win)
	return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
end

T["preview shows the lines of the row under the cursor and follows it"] = function()
	honcho.choose("Method", choices, {
		preview = function(row)
			return { "about " .. row.choice.value }
		end,
	}, h.noop)
	local p = h.picker(3)
	h.wait_for(function()
		return #previews() == 1
	end)
	eq(preview_text(previews()[1]), { "about merge" })
	h.select(p, "Rebase")
	h.wait_for(function()
		return #previews() == 1 and preview_text(previews()[1])[1] == "about rebase"
	end)
end

T["preview cuts long lists and says how many are left"] = function()
	honcho.choose("Method", choices, {
		preview = function()
			local lines = {}
			for i = 1, 40 do
				lines[i] = "line " .. i
			end
			return lines
		end,
	}, h.noop)
	h.picker(3)
	h.wait_for(function()
		return #previews() == 1
	end)
	local text = preview_text(previews()[1])
	eq(#text <= 12, true)
	eq(text[#text], ("+%d more"):format(40 - (#text - 1)))
	eq(text[1], "line 1")
end

T["preview closes with the picker on cancel and on confirm, and the focus comes back"] = function()
	for _, how in ipairs({ "cancel", "confirm" }) do
		local buf = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_set_current_buf(buf)
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "one", "two" })
		vim.api.nvim_win_set_cursor(0, { 2, 1 })
		local win = vim.api.nvim_get_current_win()
		honcho.choose("Method", choices, {
			preview = function()
				return { "x" }
			end,
		}, h.noop)
		local p = h.picker(3)
		h.wait_for(function()
			return #previews() == 1
		end)
		if how == "cancel" then
			p:close()
		else
			h.action(p, "confirm")
		end
		h.wait_for(function()
			return #previews() == 0 and vim.api.nvim_get_current_win() == win
		end)
		eq(vim.api.nvim_win_get_cursor(win), { 2, 1 })
		eq(vim.api.nvim_get_mode().mode, "n")
	end
end

T["preview must be a function"] = function()
	local notes, restore = h.capture_notifications()
	honcho.choose("Method", choices, { preview = "x" }, h.noop)
	restore()
	eq(#notes, 1)
end

return T
