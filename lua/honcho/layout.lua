local config = require("honcho.config")
local highlight = require("honcho.highlight")

local M = {}

---@param chunks snacks.picker.Highlight[]
---@return string
function M.text(chunks)
	local parts = {}
	for _, chunk in ipairs(chunks) do
		parts[#parts + 1] = chunk[1]
	end
	return table.concat(parts)
end

--- The "select" preset defaults to 80-100 columns and 40% of the screen, far too big
--- for a handful of short rows: sized to the content, with min and max pinned so the
--- preset can't stretch it back.
---@param title string
---@param rows string[] display text of every row
---@param opts { width?: integer, border?: HonchoColor }
---@return snacks.picker.layout.Config
function M.fit(title, rows, opts)
	local cfg = config.options.advanced.layout
	local width = opts.width
	if not width then
		local widest = vim.fn.strdisplaywidth(title) + 4
		for _, row in ipairs(rows) do
			widest = math.max(widest, vim.fn.strdisplaywidth(row))
		end
		width = math.max(cfg.min_width, math.min(widest + cfg.padding_x, vim.o.columns - 4))
	end
	local height = math.min(#rows + cfg.padding_y, math.max(5, math.floor(vim.o.lines * cfg.max_height)))

	local box = {
		width = width,
		min_width = width,
		max_width = width,
		height = height,
		min_height = height,
		max_height = height,
	}
	local winhighlight = highlight.border(opts.border)
	if winhighlight then
		box.wo = { winhighlight = winhighlight }
	end
	return { preset = "select", layout = box }
end

return M
