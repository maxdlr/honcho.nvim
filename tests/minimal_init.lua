local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local deps_dir = vim.env.HONCHO_DEPS or (root .. "/.tests/deps")

local deps = {
	["mini.nvim"] = "https://github.com/echasnovski/mini.nvim",
	["snacks.nvim"] = "https://github.com/folke/snacks.nvim",
}

vim.opt.runtimepath:prepend(root)
for name, url in pairs(deps) do
	local path = deps_dir .. "/" .. name
	if not vim.uv.fs_stat(path) then
		vim.fn.system({ "git", "clone", "--depth=1", url, path })
	end
	vim.opt.runtimepath:append(path)
end

vim.o.swapfile = false
vim.o.showmode = false
require("mini.test").setup()

---Fake clipboard in a Lua table: no test touches the system clipboard. `require("tests.helpers").clipboard` is it.
_G.HONCHO_TEST_CLIPBOARD = { lines = {}, regtype = "v" }
local function copy(lines, regtype)
	_G.HONCHO_TEST_CLIPBOARD.lines, _G.HONCHO_TEST_CLIPBOARD.regtype = lines, regtype
end
local function paste()
	return { _G.HONCHO_TEST_CLIPBOARD.lines, _G.HONCHO_TEST_CLIPBOARD.regtype }
end
vim.g.clipboard = {
	name = "honcho-test",
	copy = { ["+"] = copy, ["*"] = copy },
	paste = { ["+"] = paste, ["*"] = paste },
	cache_enabled = 0,
}
