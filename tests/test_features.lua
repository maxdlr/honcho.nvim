local config = require("honcho.config")
local core = require("honcho.core")
local h = require("tests.helpers")
local honcho = require("honcho")
local menu = require("honcho.menu")
local validate = require("honcho.validate")
local eq = MiniTest.expect.equality

local noop = h.noop
local notifications, restore_notify

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			notifications, restore_notify = h.capture_notifications()
			h.reset_clipboard()
			vim.cmd("silent! only | enew!")
		end,
		post_case = function()
			h.close_pickers()
			restore_notify()
			config.setup()
			vim.fn.setreg('"', "")
		end,
	},
})

local function cmd(label, extra)
	return vim.tbl_extend("force", { label = label, action = noop }, extra or {})
end

local function texts(chunks)
	return vim.tbl_map(function(c)
		return c[1]
	end, chunks)
end

local function timers()
	return vim.tbl_count(core.timers)
end

---@param p snacks.Picker
local function confirm_on(p, label)
	h.select(p, label)
	h.action(p, "confirm")
end

T["has"] = function()
	for _, name in ipairs({ "focus", "float", "actions", "copy", "remember", "auto_keys", "async", "desc_chunks" }) do
		eq(honcho.has(name), true)
	end
	eq(honcho.has("nope"), false)
	eq(honcho.has(nil), false)
	eq(honcho.api_version, 1)
end

T["copy"] = MiniTest.new_set()

T["copy"]["copies a string and notifies once"] = function()
	honcho.menu("T", { { label = "Copy it", copy = "some text" } })
	confirm_on(h.picker(1), "Copy it")
	h.wait_for(function()
		return #notifications > 0
	end)
	eq(vim.fn.getreg('"'), "some text")
	eq(#notifications, 1)
	eq({ notifications[1].title, notifications[1].msg }, { "Honcho · Copied", "some text" })
end

T["copy"]["only ever uses the fake clipboard"] = function()
	eq(vim.g.clipboard.name, "honcho-test")
	honcho.menu("T", { { label = "Copy it", copy = "fake only" } })
	confirm_on(h.picker(1), "Copy it")
	h.wait_for(function()
		return #notifications > 0
	end)
	eq(h.clipboard.lines, { "fake only" })
	eq(vim.fn.getreg("+"), "fake only")
	h.reset_clipboard()
	eq(h.clipboard.lines, {})
end

T["copy"]["calls a function with the context and cuts long text"] = function()
	local seen
	honcho.menu("T", {
		{
			label = "Copy it",
			copy = function(ctx)
				seen = ctx
				return string.rep("long ", 40)
			end,
		},
	})
	confirm_on(h.picker(1), "Copy it")
	h.wait_for(function()
		return #notifications > 0
	end)
	eq(seen.win, vim.api.nvim_get_current_win())
	eq(vim.fn.getreg('"'), string.rep("long ", 40))
	eq(#notifications[1].msg, 60)
	eq(notifications[1].msg:sub(-3), "...")
end

T["copy"]["copies nothing for an empty result"] = function()
	honcho.menu("T", { { label = "Copy it", copy = function() end } })
	confirm_on(h.picker(1), "Copy it")
	vim.wait(100)
	eq(#notifications, 0)
end

T["copy"]["cannot be combined with action or items"] = function()
	eq(
		validate.items({ { label = "a", copy = "x", action = noop } }),
		"items[1].copy cannot be combined with `action` or `items`"
	)
	eq(
		validate.items({ { label = "a", copy = "x", items = {} } }),
		"items[1].copy cannot be combined with `action` or `items`"
	)
	eq(validate.items({ { label = "a", copy = 1 } }), "items[1].copy must be a string or a function returning one")
	eq(validate.items({ { label = "a", copy = "x" } }), nil)
	eq(honcho.menu("T", { { label = "a", copy = "x", action = noop } }), nil)
	eq(#notifications, 1)
end

T["remember"] = MiniTest.new_set()

local function open_remembering(title, opts)
	local p = honcho.menu(title, { cmd("a"), cmd("b"), cmd("c") }, opts)
	return h.picker(3)
end

T["remember"]["starts on the item used last"] = function()
	local p = open_remembering("Mem 1", { remember = true })
	confirm_on(p, "c")
	vim.wait(50)
	p = open_remembering("Mem 1", { remember = true })
	eq(h.settle(p, 3), 3)
	p:close()
end

T["remember"]["is keyed by the string, not the title"] = function()
	confirm_on(open_remembering("Mem 2", { remember = "shared" }), "b")
	vim.wait(50)
	local p = open_remembering("Another title", { remember = "shared" })
	eq(h.settle(p, 2), 2)
	p:close()
	vim.wait(30)
	p = open_remembering("Mem 2", {})
	eq(h.settle(p, 1), 1)
end

T["remember"]["is off by default and yields to focus"] = function()
	confirm_on(open_remembering("Mem 3", { remember = true }), "c")
	vim.wait(50)
	eq(h.settle(open_remembering("Mem 3", { remember = true, focus = 1 }), 1), 1)
end

T["remember"]["keeps one memory per submenu"] = function()
	local items = { { label = "More", items = { cmd("x"), cmd("y"), cmd("z") } }, cmd("top") }
	honcho.menu("Mem 4", items, { remember = true })
	confirm_on(h.picker(2), "More")
	h.wait_for(function()
		return Snacks.picker.get()[1].title == "More"
	end)
	confirm_on(h.picker(3), "z")
	vim.wait(50)
	honcho.menu("Mem 4", items, { remember = true })
	local p = h.picker(2)
	eq(h.settle(p, 1), 1)
	confirm_on(p, "More")
	h.wait_for(function()
		return Snacks.picker.get()[1].title == "More"
	end)
	eq(h.settle(h.picker(3), 3), 3)
end

T["auto_keys"] = MiniTest.new_set()

T["auto_keys"]["gives the first free letter, skipping reserved and used keys"] = function()
	local log = {}
	local function run(name)
		return function()
			log[#log + 1] = name
		end
	end
	local p = honcho.menu("T", {
		cmd("Hello", { action = run("hello") }),
		cmd("Open", { key = "o" }),
		cmd("Orange", { action = run("orange") }),
		cmd("Off", { enabled = true, disabled = "no" }),
		honcho.separator("x"),
		cmd("Hi", { action = run("hi") }),
	}, { auto_keys = true })
	h.picker(5)
	local keys = {}
	for _, row in ipairs(p:items()) do
		keys[row.entry.label] = row.entry.key
	end
	eq(keys.Hello, "e")
	eq(keys.Open, "o")
	eq(keys.Orange, "r")
	eq(keys.Off, nil)
	eq(keys.Hi, "i" == "i" and nil or nil)
end

T["auto_keys"]["leave h, j, k, i, q and the other reserved keys alone"] = function()
	local p = honcho.menu("T", { cmd("Hiq") }, { auto_keys = true })
	h.picker(1)
	eq(p:items()[1].entry.key, nil)
end

T["auto_keys"]["run their item on the key"] = function()
	local ran
	honcho.menu("T", {
		cmd("Beta"),
		cmd("Gamma", {
			action = function()
				ran = true
			end,
		}),
	}, { auto_keys = true })
	h.picker(2)
	vim.api.nvim_feedkeys("a", "x", false)
	h.wait_for(function()
		return ran
	end)
	eq(ran, true)
end

T["auto_keys"]["do not change the items given"] = function()
	local items = { cmd("Beta") }
	honcho.menu("T", items, { auto_keys = true })
	h.picker(1)
	eq(items[1].key, nil)
end

T["async"] = MiniTest.new_set()

---@return fun(items: table[])[] pending, fun(ctx: table, done: fun(items: table[])) items
local function deferred()
	local pending = {}
	return pending, function(ctx, done)
		pending[#pending + 1] = done
	end
end

T["async"]["opens at once with a spinner, then fills the list"] = function()
	local pending, items = deferred()
	local p = honcho.menu("Loading", items)
	h.wait_for(function()
		return p ~= nil and not p.closed
	end)
	eq(timers(), 1)
	h.wait_for(function()
		return p.title ~= "Loading"
	end)
	eq(p.title:sub(-8), " Loading")
	eq(p:count(), 0)
	pending[1]({ cmd("one"), cmd("two") })
	h.wait_for(function()
		return p:count() == 2
	end)
	eq(h.labels(p), { "one", "two" })
	eq(p.title, "Loading")
	eq(timers(), 0)
end

T["async"]["resizes the window to the new rows"] = function()
	local pending, items = deferred()
	local p = honcho.menu("Loading", items)
	local before = vim.api.nvim_win_get_height(p.list.win.win)
	local rows = {}
	for i = 1, 8 do
		rows[i] = cmd("row " .. i)
	end
	pending[1](rows)
	h.wait_for(function()
		return p:count() == 8
	end)
	vim.wait(50)
	eq(vim.api.nvim_win_get_height(p.list.win.win) > before, true)
end

T["async"]["runs the action of a filled item"] = function()
	local pending, items = deferred()
	local ran
	local p = honcho.menu("Loading", items)
	pending[1]({
		cmd("go", {
			action = function()
				ran = true
			end,
		}),
	})
	h.wait_for(function()
		return p:count() == 1
	end)
	h.action(p, "confirm")
	h.wait_for(function()
		return ran
	end)
	eq(ran, true)
end

T["async"]["binds the keys of the filled items"] = function()
	local pending, items = deferred()
	local ran
	local p = honcho.menu("Loading", items)
	pending[1]({
		cmd("go", {
			key = "g2",
			action = noop,
		}),
	})
	eq(#notifications, 1)
	p:close()
	pending, items = deferred()
	p = honcho.menu("Loading", items)
	pending[1]({
		cmd("go", {
			key = "n",
			action = function()
				ran = true
			end,
		}),
	})
	h.wait_for(function()
		return p:count() == 1 and vim.api.nvim_get_current_win() == p.list.win.win
	end)
	vim.api.nvim_feedkeys("n", "x", false)
	h.wait_for(function()
		return ran
	end)
	eq(ran, true)
end

T["async"]["can be closed with the spinner running, and stops the timer"] = function()
	local pending, items = deferred()
	local closed = false
	local p = honcho.menu("Loading", items, {
		on_cancel = function()
			closed = true
		end,
	})
	eq(timers(), 1)
	p:close()
	eq(timers(), 0)
	h.wait_for(function()
		return closed
	end)
	pending[1]({ cmd("late") })
	vim.wait(50)
	eq(#notifications, 0)
	eq(timers(), 0)
end

T["async"]["closes with q from the list while loading"] = function()
	local _, items = deferred()
	local p = honcho.menu("Loading", items)
	h.wait_for(function()
		return p.list.win.win and vim.api.nvim_win_is_valid(p.list.win.win)
	end)
	p.list.win:focus()
	vim.api.nvim_feedkeys("q", "x", false)
	h.wait_for(function()
		return p.closed
	end)
	eq(p.closed, true)
	eq(timers(), 0)
end

T["async"]["an item list given at once needs no spinner"] = function()
	local p = honcho.menu("Now", function(_, done)
		done({ cmd("fast") })
	end)
	h.wait_for(function()
		return p:count() == 1
	end)
	eq(timers(), 0)
	eq(h.labels(p), { "fast" })
end

T["async"]["reports invalid items and an error in the function"] = function()
	local p = honcho.menu("Bad", function(_, done)
		done({ { "positional" } })
	end)
	h.wait_for(function()
		return p.closed
	end)
	eq(notifications[1].msg, "Bad: items[1].label must be a string (positional entries are not supported)")
	eq(timers(), 0)
	eq(
		honcho.menu("Boom", function(_, _)
			error("boom")
		end),
		nil
	)
	eq(#notifications, 2)
	eq(timers(), 0)
end

T["async"]["ignores a second done"] = function()
	local pending, items = deferred()
	local p = honcho.menu("Twice", items)
	pending[1]({ cmd("one") })
	pending[1]({ cmd("one"), cmd("two") })
	h.wait_for(function()
		return p:count() == 1
	end)
	vim.wait(50)
	eq(p:count(), 1)
end

T["async"]["fills a submenu"] = function()
	local pending, items = deferred()
	honcho.menu("Top", { { label = "More", items = items } })
	confirm_on(h.picker(1), "More")
	h.wait_for(function()
		return #pending == 1
	end)
	local child = Snacks.picker.get()[1]
	eq(child.title:match("More$") ~= nil, true)
	pending[1]({ cmd("deep") })
	h.wait_for(function()
		return child:count() == 1
	end)
	eq(h.labels(child), { "deep" })
	child:close()
	vim.wait(50)
	eq(timers(), 0)
end

T["async"]["a plain function of one parameter stays synchronous"] = function()
	local p = honcho.menu("Sync", function(ctx)
		return { cmd("a") }
	end)
	h.picker(1)
	eq(timers(), 0)
	eq(h.labels(p), { "a" })
end

T["async"]["fills the choices of a choose"] = function()
	local done
	local result
	local p = honcho.choose("Pick", function(cb)
		done = cb
	end, {}, function(values)
		result = values
	end)
	eq(timers(), 1)
	done({ { value = "x" }, { value = "y" } })
	h.wait_for(function()
		return p:count() == 2
	end)
	eq({ timers(), p.title }, { 0, "Pick" })
	vim.wait(100)
	h.select(p, "y")
	eq(h.settle(p, 2), 2)
	h.action(p, "confirm")
	h.wait_for(function()
		return result ~= nil
	end)
	eq(result, { "y" })
end

T["async"]["stops the choose spinner when closed early"] = function()
	local p = honcho.choose("Pick", function() end, {}, noop)
	eq(timers(), 1)
	p:close()
	eq(timers(), 0)
end

T["multi choose"] = MiniTest.new_set()

T["multi choose"]["shows the number selected in the title"] = function()
	local p = honcho.choose("Pick", { { value = "a" }, { value = "b" }, { value = "c" } }, { multi = true, selected = { "a" } }, noop)
	h.picker(3)
	vim.wait(50)
	eq(p.title, "Pick  <Tab> toggle · <CR> apply · 1 selected")
	h.select(p, "b")
	h.action(p, "select_and_next")
	eq(p.title, "Pick  <Tab> toggle · <CR> apply · 2 selected")
	h.action(p, "select_all")
	eq(p.title:match("3 selected$") ~= nil, true)
	h.select(p, "a")
	h.action(p, "select_and_prev")
	eq(p.title:match("2 selected$") ~= nil, true)
end

T["multi choose"]["has no count in single mode"] = function()
	local p = honcho.choose("Pick", { { value = "a" } }, {}, noop)
	h.picker(1)
	eq(p.title, "Pick")
end

T["layout"] = MiniTest.new_set()

T["layout"]["aligns the descriptions in one column"] = function()
	local rows = menu.rows({
		cmd("a", { desc = "first" }),
		cmd("longer", { desc = "second" }),
		cmd("none"),
		cmd("mid", { icon = "*", desc = "third" }),
	}, {})
	local format = menu.formatter(rows)
	local function line(i)
		return table.concat(texts(format(rows[i])))
	end
	eq(line(1), "a       first")
	eq(line(2), "longer  second")
	eq(line(3), "none")
	eq(line(4), "*  mid  third")
	eq(vim.fn.stridx(line(1), "first"), vim.fn.stridx(line(2), "second"))
end

T["layout"]["draws headings with HonchoRule and computes the text once"] = function()
	local rows = menu.rows({ cmd("a", { desc = "d" }), honcho.separator("sec") }, {})
	local format = menu.formatter(rows)
	eq(format(rows[2]), { { rows[2].entry.label, "HonchoRule" } })
	local real, calls = vim.fn.strdisplaywidth, 0
	vim.fn.strdisplaywidth = function(...)
		calls = calls + 1
		return real(...)
	end
	for _ = 1, 100 do
		format(rows[1])
		format(rows[2])
	end
	vim.fn.strdisplaywidth = real
	eq(calls, 0)
end

T["layout"]["cuts what overflows with ..."] = function()
	local rows = menu.rows({
		cmd("short", { desc = string.rep("d", 100) }),
		cmd(string.rep("l", 100)),
	}, {})
	local format = menu.formatter(rows, { width = 40 })
	local max = 40 - config.options.advanced.layout.padding_x
	for _, row in ipairs(rows) do
		local line = table.concat(texts(format(row)))
		eq(vim.fn.strdisplaywidth(line) <= max, true)
		eq(line:sub(-3), "...")
	end
	eq(table.concat(texts(format(rows[2]))):sub(1, 3), "lll")
end

T["layout"]["drops a description with no room left"] = function()
	local rows = menu.rows({ cmd(string.rep("l", 100), { desc = "desc" }) }, {})
	local line = table.concat(texts(menu.formatter(rows, { width = 40 })(rows[1])))
	eq(vim.fn.strdisplaywidth(line) <= 32, true)
	eq(line:find("desc", 1, true), nil)
end

T["layout"]["shows hints right-aligned and faint"] = function()
	local rows = menu.rows({ cmd("a", { hint = "<C-a>" }), cmd("long label", { hint = "x", desc = "d" }) }, {})
	local format = menu.formatter(rows)
	local first, second = table.concat(texts(format(rows[1]))), table.concat(texts(format(rows[2])))
	eq(vim.fn.strdisplaywidth(first), vim.fn.strdisplaywidth(second))
	eq(first:sub(-5), "<C-a>")
	eq(second:sub(-1), "x")
	eq(format(rows[1])[#format(rows[1])][2], "Comment")
end

T["layout"]["measures the window on the cut text"] = function()
	local p = honcho.menu("T", { cmd("x", { desc = string.rep("d", 400) }) })
	h.picker(1)
	vim.wait(50)
	eq(vim.api.nvim_win_get_width(p.list.win.win) <= vim.o.columns - 4, true)
end

T["inspect"] = MiniTest.new_set()

T["inspect"]["K opens the full label and description in a float"] = function()
	local desc = string.rep("long description ", 20)
	local p = honcho.menu("T", { cmd("A label", { desc = desc }), honcho.separator() })
	h.picker(2)
	h.select(p, "A label")
	local before = vim.api.nvim_get_current_win()
	eq(p.opts.win.list.keys.K[1], "honcho_inspect")
	h.action(p, "honcho_inspect")
	local float = vim.api.nvim_get_current_win()
	eq(vim.api.nvim_win_get_config(float).relative, "editor")
	eq(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(float), 0, -1, false), { "A label", "", desc })
	vim.api.nvim_feedkeys("q", "x", false)
	vim.wait(50)
	eq(vim.api.nvim_get_current_win(), before)
	eq(not p.closed, true)
end

T["inspect"]["shows the reason of a disabled row and ignores headings"] = function()
	local p = honcho.menu("T", { cmd("Off", { disabled = "checks failing" }), honcho.separator("sec") })
	h.picker(2)
	h.action(p, "honcho_inspect")
	eq(vim.api.nvim_buf_get_lines(0, 0, -1, false)[3], "checks failing")
	vim.api.nvim_feedkeys("q", "x", false)
	vim.wait(30)
end

return T
