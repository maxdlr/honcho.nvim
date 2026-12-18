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
| `honcho.float(title, lines, opts?)` | A centered info float: see [Info float](#info-float). |
| `honcho.actions(spec)` | An action registry: see [Action registry](#action-registry). |
| `honcho.focus.capture()` / `honcho.focus.restore(snapshot)` | Take and give back the focus: see [Focus](#focus). |
| `honcho.has(feature)` | `true` if this honcho has `'focus'`, `'float'`, `'actions'`, `'copy'`, `'remember'`, `'auto_keys'`, `'async'` or `'desc_chunks'`. |
| `honcho.setup(opts?)` | Optional configuration. |
| `honcho.api_version` | Bumped on breaking changes, for plugins that depend on honcho. |

### Menu items

`items` is a list, or a function `fun(ctx): items` evaluated each time the menu opens.

| Field | Type | |
|---|---|---|
| `label` | `string` | Required. |
| `action` | `fun()` \| `string` \| `false` | A function (called without arguments), a vim command, or `false` for a separator/heading row. |
| `items` | `items` \| `fun(ctx): items` \| `fun(ctx, done)` | Instead of `action`: opens a submenu. `<BS>` (empty prompt) or `h` goes back. A function with two parameters is async, see [Async items](#async-items). |
| `copy` | `string` \| `fun(ctx): string` | Instead of `action`: copies the text to `+` and `"`, with one "Copied" notification showing it (cut when long). Cannot be combined with `action` or `items`. |
| `hint` | `string` | Faint, right-aligned text. The action registry puts the user's key there. |
| `icon` | `string` | Before the label. |
| `color` | color | Icon and label color. Defaults to `colors.fg`. |
| `icon_color` | color | Color of the icon alone; the label keeps `color`. |
| `desc` | `string` \| `{ { text, color? }, ... }` | Dimmed, after the label. A list of chunks draws each piece in its own color (`color` is a palette name, a hex or a highlight group; none: the description color). Searched and shown by `K` as the joined text. |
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
| `preview` | `fun(row): string[]?`: lines shown in a float under the picker for the row under the cursor, updated as it moves, with a faint `+K more` when they do not fit. Closed with the picker. |
| `source` | Snacks source name (default `honcho_menu`), for Snacks' `sources` config. |
| `snacks` | Merged into the Snacks picker options. |
| `remember` | `true` \| `string`: the cursor starts on the item used last in this menu. The key is the string, or the title; kept in memory only; `focus` wins; each submenu has its own. |
| `auto_keys` | `true`: each selectable item without a `key` gets the first free letter of its label, skipping reserved and used keys. |

Separators, headings and disabled items are never selected: every navigation key skips them, filtering hides headings.

Descriptions line up in one column. A label or description wider than the window is cut with `...`; chunks are cut across pieces by display width. Press `K` on the row to read it whole in an info float (an item `key = 'K'` takes precedence).

### Async items

```lua
honcho.menu('Branches', function(ctx, done)
  vim.system({ 'git', 'branch', '--format=%(refname:short)' }, { text = true }, function(res)
    vim.schedule(function()
      local items = {}
      for _, name in ipairs(vim.split(vim.trim(res.stdout), '\n')) do
        items[#items + 1] = { label = name, copy = name }
      end
      done(items)
    end)
  end)
end)
```

A function with two parameters opens the menu at once with a spinner in the title; `done(items)` fills the list and resizes it. Until then `q` or `<Esc>` close it, and the spinner timer stops on close. `honcho.choose` accepts `fun(done)` for its choices the same way.

### Focus

Menus, confirmations and choices give the focus back exactly: window, buffer, cursor and mode (Normal, Insert, Visual with its selection). It happens on cancel and before an action runs, so actions run in the original window. The cursor is put back only if the buffer did not change. Submenus and confirmations give back the place of the first menu.

```lua
local snapshot = honcho.focus.capture() -- inside a honcho action: where the menu was opened
-- ... your own prompt ...
honcho.focus.restore(snapshot)          -- false when the window is gone
```

### Info float

```lua
local f = honcho.float('Details', { 'one', { { 'two', 'Title' } } }, {
  filetype = 'markdown', -- optional
  border_color = 'accent',
  width = 60,            -- optional, default: fits the content
  on_close = function() end,
  keys = { r = function(handle) handle.set_lines({ 'reloaded' }) end },
})
f.set_lines({ 'async content' })
f.close()
```

Centered, read-only, scrollable, sized to its content up to `advanced.float.max_width` / `max_height`. `q` and `<Esc>` close it and the focus comes back as above. Lines are strings or lists of `{ text, group }` chunks. The handle has `win`, `buf`, `close()`, `set_lines(lines)` and `is_open()`.

### Action registry

A plugin declares its actions once; honcho builds the `<Plug>` maps, the user's keys and the menus from that list.

```lua
local actions = honcho.actions({
  namespace = 'myplug',
  actions = {
    { id = 'open', label = 'Open', icon = '*', color = 'info', desc = 'Open the file',
      run = function(ctx) end },
    { id = 'close', label = 'Close', run = function(ctx) end,
      enabled = function(ctx) return true end },
  },
})

-- user config: id -> lhs, false = unmapped. Nothing is mapped by default.
actions.apply_keys(buf, { open = '<leader>mo', close = false })

actions.menu('My plugin', {
  { group = 'File', 'open' }, -- a group starts with a separator
  { group = '', 'close' },    -- '' is a plain rule
}, { border_color = 'accent' })
```

- `<Plug>(myplug-open)`: one map per action (Normal and Visual; `modes` in the spec changes it). `run` gets the context.
- `apply_keys(buf, keys)`: maps each `id = lhs` in the buffer to its `<Plug>`; `false` leaves it unmapped.
- `menu(title, ids, opts?)`: a honcho menu; each row shows the key bound by `apply_keys`, faint and right-aligned. Options are the menu options.
- `plug(id)`, `get(id)` and `keys` give the `<Plug>` lhs, an action and the bound keys.
- An action is `{ id, label, run }` plus optional `icon`, `color`, `desc`, `enabled`, `disabled` (as menu items).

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

In multiple mode the title shows `· N selected` and follows the toggles.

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
  palette = {           -- names usable wherever a color is; add your own, or
    accent = '#86B7FF', -- override a built-in name (by default they follow the theme,
    info = '#6BFFFF',   -- see Highlight groups)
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
    float = {
      max_width = 0.8,  -- info float, fraction of the screen
      max_height = 0.8,
    },
    snacks = {},        -- merged into every picker's Snacks options
  },
})
```

### Highlight groups

Palette names resolve to groups linked to the theme, created with `default` (a colorscheme can redefine them) and recreated on `ColorScheme`:

| Group | Links to | Palette name |
|---|---|---|
| `HonchoAccent` | `Function` | `accent` |
| `HonchoInfo` | `DiagnosticInfo` | `info` |
| `HonchoSuccess` | `DiagnosticOk` | `success` |
| `HonchoWarning` | `DiagnosticWarn` | `warning` |
| `HonchoDanger` | `DiagnosticError` | `danger` |
| `HonchoMuted` | `Comment` | `muted` |
| `HonchoRule` | foreground of `Comment`, not italic | separators and headings |

A value you give in `palette` for one of these names (hex or group) still wins; a `colors.neutral` you changed wins over `HonchoRule`.

## For plugin authors

Depend on honcho and check the API you expect:

```lua
local ok, honcho = pcall(require, 'honcho')
if not ok or honcho.api_version ~= 1 then
  vim.notify('my-plugin needs honcho.nvim (API v1)', vim.log.levels.ERROR)
end
-- optional features, for an older honcho:
if honcho.has and honcho.has('actions') then ... end
```

## Development

```sh
make test
```

Runs the [mini.test](https://github.com/echasnovski/mini.nvim) suite headless. Dependencies (mini.nvim, snacks.nvim) are cloned into `.tests/deps` on first run; set `HONCHO_DEPS=/path/to/dir` to use existing checkouts instead.
