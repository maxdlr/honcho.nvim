local config = require("honcho.config")
local layout = require("honcho.layout")
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({ hooks = { post_case = config.setup } })

T["fits the widest row plus padding, pinned"] = function()
	local box = layout.fit("T", { "short", string.rep("x", 30) }, {}).layout
	eq({ box.width, box.min_width, box.max_width }, { 38, 38, 38 })
	eq({ box.height, box.min_height, box.max_height }, { 5, 5, 5 })
end

T["fits a long title"] = function()
	eq(layout.fit(string.rep("t", 40), { "a" }, {}).layout.width, 52)
end

T["has a minimum width"] = function()
	eq(layout.fit("T", { "a" }, {}).layout.width, 20)
end

T["stays inside the screen"] = function()
	local box = layout.fit("T", { string.rep("x", 500) }, {}).layout
	eq(box.width, vim.o.columns - 4)
	local rows = {}
	for i = 1, 500 do
		rows[i] = "x"
	end
	eq(layout.fit("T", rows, {}).layout.height, math.floor(vim.o.lines * 0.6))
end

T["honours a fixed width"] = function()
	eq(layout.fit("T", { "a" }, { width = 33 }).layout.width, 33)
end

T["uses the advanced layout settings"] = function()
	config.setup({ advanced = { layout = { padding_x = 0, min_width = 1 } } })
	eq(layout.fit("T", { "abcdefghij" }, {}).layout.width, 10)
end

T["colors the border through the window, not globally"] = function()
	local box = layout.fit("T", { "a" }, { border = "Title" }).layout
	eq(box.wo, { winhighlight = "FloatBorder:Title,FloatTitle:Title" })
	eq(layout.fit("T", { "a" }, {}).layout.wo, nil)
end

T["text joins chunks"] = function()
	eq(layout.text({ { "a", "X" }, { "b" } }), "ab")
end

return T
