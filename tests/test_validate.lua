local validate = require("honcho.validate")
local eq = MiniTest.expect.equality

local noop = function() end

local T = MiniTest.new_set()

T["items"] = MiniTest.new_set()

T["items"]["accepts every documented field"] = function()
	eq(
		validate.items({
			{
				label = "a",
				action = noop,
				icon = "i",
				color = "danger",
				desc = "d",
				key = "m",
				enabled = noop,
				disabled = "why",
				confirm = { title = "t", lines = { "l" }, label = "Do", color = "#ffffff" },
			},
			{ label = "b", action = "Explore", confirm = true },
			{ label = "c", items = { { label = "d", action = noop } } },
			{ label = "e", items = noop, disabled = true },
			{ label = "---", action = false },
		}),
		nil
	)
end

T["items"]["rejects bad entries"] = function()
	local cases = {
		{ { x = 1 }, "items must be a list" },
		{ { "a" }, "items[1] must be a table" },
		{ { { "a", noop } }, "items[1].label must be a string (positional entries are not supported)" },
		{ { { label = "a" } }, "items[1] needs exactly one of `action` (function, vim command or false) and `items`" },
		{ { { label = "a", action = noop, items = {} } }, "items[1] needs exactly one of `action` (function, vim command or false) and `items`" },
		{ { { label = "a", action = true } }, "items[1].action must be a function, a vim command string, or false" },
		{ { { label = "a", items = 1 } }, "items[1].items must be a list or a function returning one" },
		{ { { label = "a", action = noop, color = 1 } }, "items[1].color must be a string" },
		{ { { label = "a", action = noop, enabled = "x" } }, "items[1].enabled must be a boolean or a function" },
		{ { { label = "a", action = noop, disabled = 1 } }, "items[1].disabled must be a boolean, a reason string or a function" },
		{ { { label = "a", action = noop, confirm = 1 } }, "items[1].confirm must be true, a title string or { title?, lines?, label?, color? }" },
		{ { { label = "a", action = noop, key = "ab" } }, "items[1].key must be a single character" },
		{ { { label = "a", action = noop, key = "j" } }, 'items[1].key "j" is reserved for navigation' },
		{
			{ { label = "a", action = noop, key = "x" }, { label = "b", action = noop, key = "x" } },
			'items[2].key "x" is already used by items[1]',
		},
	}
	for _, case in ipairs(cases) do
		eq(validate.items(case[1]), case[2])
	end
end

T["picker_opts"] = function()
	eq(validate.picker_opts({ border_color = "x", width = 3, focus = 1, on_cancel = noop, source = "s", snacks = {} }), nil)
	eq(validate.picker_opts({ width = 0 }), "opts.width must be a positive number")
	eq(validate.picker_opts({ on_close = 1 }), "opts.on_close must be a function")
	eq(validate.picker_opts({ focus = "x" }), "opts.focus must be an index or a function")
end

T["choices"] = function()
	eq(validate.choices({ { value = "a" }, { value = 1, label = "one", color = "#fff000" } }), nil)
	eq(validate.choices({ {} }), "choices[1].value is required")
	eq(validate.choices({ { value = 1 } }), "choices[1].label is required when value is not a string")
end

T["confirm"] = function()
	eq(validate.confirm({ title = "t", on_confirm = noop, lines = { "a" } }), nil)
	eq(validate.confirm({ on_confirm = noop }), "confirm.title must be a string")
	eq(validate.confirm({ title = "t" }), "confirm.on_confirm must be a function")
end

T["accepts the options of the new features"] = function()
	eq(validate.picker_opts({ remember = true, auto_keys = true }), nil)
	eq(validate.picker_opts({ remember = "key" }), nil)
	eq(validate.picker_opts({ remember = 1 }), "opts.remember must be true or a string")
	eq(validate.picker_opts({ auto_keys = "yes" }), "opts.auto_keys must be a boolean")
end

T["checks hint"] = function()
	eq(validate.items({ { label = "a", action = noop, hint = 1 } }), "items[1].hint must be a string")
	eq(validate.items({ { label = "a", action = noop, hint = "<C-a>" } }), nil)
end

T["desc chunks and icon_color"] = function()
	eq(validate.items({ { label = "a", action = noop, desc = { { "x", "info" }, { "y" } }, icon_color = "info" } }), nil)
	eq(validate.items({ { label = "a", action = noop, desc = 1 } }), "items[1].desc must be a string or a list of { text, color? } chunks")
	eq(validate.items({ { label = "a", action = noop, desc = { a = 1 } } }), "items[1].desc must be a string or a list of { text, color? } chunks")
	eq(validate.items({ { label = "a", action = noop, desc = { { 1 } } } }), "items[1].desc[1] must be { text, color? } with strings")
	eq(validate.items({ { label = "a", action = noop, desc = { { "x", 2 } } } }), "items[1].desc[1] must be { text, color? } with strings")
	eq(validate.items({ { label = "a", action = noop, icon_color = 1 } }), "items[1].icon_color must be a string")
end

return T
