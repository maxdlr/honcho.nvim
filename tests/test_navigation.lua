local navigation = require("honcho.navigation")
local eq = MiniTest.expect.equality

-- "x" = selectable, "-" = separator
local function layout(pattern)
	return #pattern, function(idx)
		return pattern:sub(idx, idx) == "x"
	end
end

local T = MiniTest.new_set()

T["next_selectable"] = MiniTest.new_set()

T["next_selectable"]["moves to the adjacent entry"] = function()
	local n, sel = layout("xxx")
	eq(navigation.next_selectable(n, sel, 1, 1, false), 2)
	eq(navigation.next_selectable(n, sel, 3, -1, false), 2)
end

T["next_selectable"]["skips consecutive separators"] = function()
	local n, sel = layout("x--x")
	eq(navigation.next_selectable(n, sel, 1, 1, false), 4)
	eq(navigation.next_selectable(n, sel, 4, -1, false), 1)
end

T["next_selectable"]["returns nil at the edge without cycling"] = function()
	local n, sel = layout("xx-")
	eq(navigation.next_selectable(n, sel, 2, 1, false), nil)
	eq(navigation.next_selectable(n, sel, 1, -1, false), nil)
end

T["next_selectable"]["wraps around separators when cycling"] = function()
	local n, sel = layout("-x-x-")
	eq(navigation.next_selectable(n, sel, 4, 1, true), 2)
	eq(navigation.next_selectable(n, sel, 2, -1, true), 4)
end

T["next_selectable"]["returns nil when nothing is selectable"] = function()
	local n, sel = layout("---")
	eq(navigation.next_selectable(n, sel, 1, 1, true), nil)
end

T["nearest_selectable"] = MiniTest.new_set()

T["nearest_selectable"]["keeps a selectable position"] = function()
	local n, sel = layout("x-x")
	eq(navigation.nearest_selectable(n, sel, 3), 3)
end

T["nearest_selectable"]["prefers the next entry"] = function()
	local n, sel = layout("x-x")
	eq(navigation.nearest_selectable(n, sel, 2), 3)
end

T["nearest_selectable"]["falls back to the previous entry"] = function()
	local n, sel = layout("x--")
	eq(navigation.nearest_selectable(n, sel, 3), 1)
end

T["nearest_selectable"]["returns nil for separators only"] = function()
	local n, sel = layout("--")
	eq(navigation.nearest_selectable(n, sel, 1), nil)
end

return T
