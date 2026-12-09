local M = {}

-- Snacks pickers don't remap FloatBorder/FloatTitle to their own groups, so
-- overriding these directly changes the picker's border/title color.
local BORDER_GROUPS = { "FloatBorder", "FloatTitle" }

---@type table<string, string>
local fg_groups = {}

-- `:colorscheme` runs `:hi clear`, which deletes our groups; forget them so
-- they get recreated on next use.
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("HonchoHighlight", { clear = true }),
	callback = function()
		fg_groups = {}
	end,
})

---@param hex string e.g. "#FF8800"
---@return string group
function M.fg_group(hex)
	local group = fg_groups[hex]
	if not group then
		group = "HonchoColor" .. hex:gsub("^#", ""):upper()
		vim.api.nvim_set_hl(0, group, { fg = hex })
		fg_groups[hex] = group
	end
	return group
end

---@param hex string
---@return fun() restore
function M.override_border(hex)
	local previous = {}
	for _, group in ipairs(BORDER_GROUPS) do
		previous[group] = vim.api.nvim_get_hl(0, { name = group, create = false })
		vim.api.nvim_set_hl(0, group, { fg = hex })
	end
	return function()
		for group, hl in pairs(previous) do
			vim.api.nvim_set_hl(0, group, hl)
		end
	end
end

return M
