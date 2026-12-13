local config = require("honcho.config")
local health = require("honcho.health")
local eq = MiniTest.expect.equality

local original = health.has_module

local T = MiniTest.new_set({
	hooks = {
		post_case = function()
			health.has_module = original
			config.setup()
		end,
	},
})

---@param items HonchoHealthItem[]
---@param status string
---@param fragment string
---@return boolean
local function has(items, status, fragment)
	for _, item in ipairs(items) do
		if item.status == status and item.message:find(fragment, 1, true) then
			return true
		end
	end
	return false
end

T["is healthy on a good install"] = function()
	local items = health.collect()
	eq(has(items, "ok", "Neovim"), true)
	eq(has(items, "ok", "snacks.nvim found"), true)
	eq(has(items, "ok", "configuration is valid"), true)
	eq(has(items, "info", "API version"), true)
end

T["errors when snacks.nvim is missing"] = function()
	health.has_module = function()
		return false
	end
	eq(has(health.collect(), "error", "snacks.nvim not found"), true)
end

T["errors on an invalid configuration"] = function()
	config.setup({ confirm = { focus = "middle" }, advanced = { layout = { max_height = 3 } } })
	local items = health.collect()
	eq(has(items, "error", "confirm.focus"), true)
	eq(has(items, "error", "max_height"), true)
	eq(has(items, "ok", "configuration is valid"), false)
end

T["check reports through vim.health"] = function()
	local seen = {}
	local real = vim.health
	vim.health = {
		start = function(name)
			seen.start = name
		end,
		ok = function() end,
		warn = function() end,
		error = function() end,
		info = function() end,
	}
	local ok, err = pcall(health.check)
	vim.health = real
	assert(ok, err)
	eq(seen.start, "honcho")
end

return T
