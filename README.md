# honcho.nvim

Menus, confirmation dialogs and choice lists for Neovim, on top of the Snacks picker. Build a list of labeled actions and open it wherever you want; plugins can depend on honcho for all their menus.

## Preview

https://github.com/user-attachments/assets/00fac9f3-0dfc-4bc0-866a-60aa5bafb259

## Requirements

Neovim 0.10+ and [snacks.nvim](https://github.com/folke/snacks.nvim) (the `picker` module).

## Quick start

```lua
local honcho = require('honcho')

vim.keymap.set('n', '<leader>o', honcho.picker('Tasks', {
  { label = 'Say hello', icon = '*', action = function() print('hello') end },
  honcho.separator('files'),
  { label = 'Explore', action = 'Explore', color = 'info', desc = 'netrw' },
  { label = 'Wipe buffers', action = '%bwipeout', color = 'danger', confirm = true },
}, { border_color = 'accent' }))
```

## API

| Function | Does |
|---|---|
| `honcho.menu(title, items, opts?)` | Opens a menu now. |
| `honcho.picker(title, items, opts?)` | Returns a function that opens it: for keymaps and commands. |
| `honcho.confirm(spec)` | Opens a confirmation dialog. |
| `honcho.choose(title, choices, opts?, on_done)` | Single or multiple choice. |
| `honcho.separator(name?)` | A separator row: `─────────── name`. |
| `honcho.setup(opts?)` | Optional configuration. |
| `honcho.api_version` | Bumped on breaking changes, for plugins that depend on honcho. |

### Menu items

`items` is a list, or a function `fun(ctx): items` evaluated each time the menu opens.

| Field | Type | |
|---|---|---|
| `label` | `string` | Required. |
| `action` | `fun()` \| `string` \| `false` | A function (called without arguments), a vim command, or `false` for a separator/heading row. |
| `items` | `items` \| `fun(ctx): items` | Instead of `action`: opens a submenu. `<BS>` (empty prompt) or `h` goes back. |
| `icon` | `string` | Before the label. |
| `color` | color | Icon and label color. Defaults to `colors.fg`. |
| `desc` | `string` | Dimmed, after the label. Searched when filtering. |
| `key` | `string` | Shortcut: one character that runs the item. A menu with keys opens with the list focused (`i` or `/` to filter). `h j k i q g G z / ?` are reserved. |
| `enabled` | `boolean` \| `fun(ctx): boolean` | `false` hides the item. |
| `disabled` | `boolean` \| `string` \| `fun(ctx)` | Grayed out and never selected; a string is shown as the reason. |
| `confirm` | `true` \| `string` \| `{ title?, lines?, label?, color? }` | Asks before running the action. A string is the dialog title. |

A **color** is a hex value (`'#7aa2f7'`), a palette name (`'danger'`) or a highlight group (`'Title'`).

Item functions (`items`, `enabled`, `disabled`) get a **context** describing where the menu was opened from:

```lua
---@class HonchoContext
---@field buf integer
---@field win integer
---@field mode string            -- vim.fn.mode() at open time
---@field range? { [1]: integer, [2]: integer }  -- visual selection lines
```

Actions are called without arguments, so `action = gitsigns.stage_hunk` works as is. For an action that needs the context, build the items from it:

```lua
vim.keymap.set('x', '<leader>gs', honcho.picker('Git', function(ctx)
  return {
    { label = 'Stage selection', action = function() gitsigns.stage_hunk(ctx.range) end },
  }
end))
```

Actions run after the menu has closed, in the window it was opened from.

### Menu options

| Option | |
|---|---|
| `border_color` | Border and title color, for this menu only. |
| `width` | Fixed width; by default the window fits its content. |
| `focus` | Item index, or `fun(item): boolean`: where the cursor starts. |
| `on_cancel` | Closed without picking anything. |
| `on_close` | After the action or the cancel, always. |
| `source` | Snacks source name (default `honcho_menu`), for Snacks' `sources` config. |
| `snacks` | Merged into the Snacks picker options. |

Separators, headings and disabled items are never selected: every navigation key skips them, filtering hides headings.

### Confirmation

```lua
honcho.confirm({
  title = 'Merge #12',
  lines = { 'Squash and merge into main' }, -- optional explanation rows
  label = 'Merge',                          -- confirm button, default 'Confirm'
  icon = nil,                              -- optional, default icons.confirm
  color = 'danger',                         -- default from config
  on_confirm = function() ... end,
  on_cancel = function() ... end,           -- optional
  on_close = function() ... end,            -- optional, after either
  border_color = 'accent',                  -- optional
})
```

The cursor starts on Cancel, so a stray `<CR>` never confirms (see `confirm.focus`).

### Choices

```lua
honcho.choose('Labels', {
  { value = 'bug', color = '#d73a4a', desc = 'Something is broken' },
  { value = 'docs', label = 'Documentation' },
}, { multi = true, selected = { 'bug' } }, function(values)
  print(vim.inspect(values))
end)
```

| Option | |
|---|---|
| `multi` | `<Tab>` toggles, `<CR>` applies. Without any toggle, the row under the cursor. |
| `selected` | Values that start selected (bold). In single mode the cursor starts on the first. |
| `border_color`, `width`, `on_cancel`, `on_close`, `source`, `snacks` | As for menus. |

A choice is `{ value, label?, icon?, color?, desc? }`; `label` defaults to `value`. `on_done(values)` is not called when the dialog is cancelled.

## Configuration

Every field is optional; these are the defaults.

```lua
require('honcho').setup({
  colors = {
    fg = 'Normal',      -- labels without a color
    neutral = 'Comment', -- separators, headings, disabled items
    desc = 'Comment',
    key = 'Special',
    border = nil,       -- every menu's border; nil keeps the colorscheme's
  },
  palette = {           -- names usable wherever a color is; add your own
    accent = '#86B7FF',
    info = '#6BFFFF',
    success = '#7AE35F',
    warning = '#FFB443',
    danger = '#F85149',
    muted = '#8B949E',
  },
  icons = { confirm = '', cancel = '', submenu = '' }, -- Nerd Font check, times, chevron-right
  confirm = { label = 'Confirm', cancel = 'Cancel', color = 'danger', focus = 'cancel' },
  separator = { char = '─', width = 11 },

  advanced = {
    layout = {
      padding_x = 8,    -- columns added to the widest row
      padding_y = 3,    -- rows added to the item count
      min_width = 20,
      max_height = 0.6, -- fraction of the screen
    },
    snacks = {},        -- merged into every picker's Snacks options
  },
})
```

## For plugin authors

Depend on honcho and check the API you expect:

```lua
local ok, honcho = pcall(require, 'honcho')
if not ok or honcho.api_version ~= 1 then
  vim.notify('my-plugin needs honcho.nvim (API v1)', vim.log.levels.ERROR)
end
```

## Development

```sh
make test
```

Runs the [mini.test](https://github.com/echasnovski/mini.nvim) suite headless. Dependencies (mini.nvim, snacks.nvim) are cloned into `.tests/deps` on first run; set `HONCHO_DEPS=/path/to/dir` to use existing checkouts instead.
