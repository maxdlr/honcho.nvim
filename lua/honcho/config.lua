---@alias HonchoColor string A hex color ("#7aa2f7"), a palette name ("danger") or a highlight group ("Comment").

---@class HonchoConfigColors
---@field fg HonchoColor Item labels without their own color.
---@field neutral HonchoColor Separators, headings and disabled items.
---@field desc HonchoColor Descriptions.
---@field key HonchoColor Shortcut keys.
---@field border? HonchoColor Border and title of every menu; nil keeps the colorscheme's.

---@class HonchoConfigIcons
---@field confirm string
---@field cancel string
---@field submenu string

---@class HonchoConfigConfirm
---@field label string
---@field cancel string
---@field color HonchoColor
---@field focus "cancel"|"confirm" Where the cursor starts, so a stray <CR> never confirms by default.

---@class HonchoConfigSeparator
---@field char string
---@field width integer

---@class HonchoConfigLayout
---@field padding_x integer Columns added to the widest row: the list's gutter plus breathing room.
---@field padding_y integer Rows added to the item count: the prompt, its border, one spare.
---@field min_width integer
---@field max_height number Fraction of the screen height.

---@class HonchoConfigFloat
---@field max_width number Fraction of the screen width.
---@field max_height number Fraction of the screen height.

---@class HonchoConfigAdvanced
---@field layout HonchoConfigLayout
---@field float HonchoConfigFloat
---@field snacks table Merged into every picker's Snacks options.

---@class HonchoConfig
---@field colors HonchoConfigColors
---@field palette table<string, string> Named colors usable anywhere a color is accepted.
---@field icons HonchoConfigIcons
---@field confirm HonchoConfigConfirm
---@field separator HonchoConfigSeparator
---@field advanced HonchoConfigAdvanced

local M = {}

---@type HonchoConfig
local defaults = {
	colors = {
		fg = "Normal",
		neutral = "Comment",
		desc = "Comment",
		key = "Special",
		border = nil,
	},
	palette = {
		accent = "#86B7FF",
		info = "#6BFFFF",
		success = "#7AE35F",
		warning = "#FFB443",
		danger = "#F85149",
		muted = "#8B949E",
	},
	--- Byte escapes: literal Nerd Font glyphs get lost by some editors and formatters.
	icons = {
		confirm = "\239\128\140", --- nf-fa-check, U+F00C
		cancel = "\239\128\141", --- nf-fa-times, U+F00D
		submenu = "\239\129\148", --- nf-fa-chevron_right, U+F054
	},
	confirm = {
		label = "Confirm",
		cancel = "Cancel",
		color = "danger",
		focus = "cancel",
	},
	separator = {
		char = "─",
		width = 11,
	},
	advanced = {
		layout = {
			padding_x = 8,
			padding_y = 3,
			min_width = 20,
			max_height = 0.6,
		},
		float = {
			max_width = 0.8,
			max_height = 0.8,
		},
		snacks = {},
	},
}

---Defaults a user value is compared with: a palette or color left untouched keeps the theme-linked groups.
M.defaults = defaults

---@type HonchoConfig
M.options = vim.deepcopy(defaults)

---@param opts? HonchoConfig|{}
function M.setup(opts)
	M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

return M
