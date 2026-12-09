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
