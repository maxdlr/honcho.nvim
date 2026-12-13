local eq = MiniTest.expect.equality

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local doc = table.concat(vim.fn.readfile(root .. "/doc/honcho.txt"), "\n")

local T = MiniTest.new_set()

T["documents every public function"] = function()
	local honcho = require("honcho")
	for name, value in pairs(honcho) do
		local tag = type(value) == "function" and ("honcho." .. name .. "()") or ("honcho." .. name)
		eq(doc:find("*" .. tag .. "*", 1, true) ~= nil, true, "no help tag for " .. tag)
	end
end

T["documents every default option"] = function()
	local function walk(prefix, tbl)
		for key, value in pairs(tbl) do
			local path = prefix == "" and key or (prefix .. "." .. key)
			if type(value) == "table" and next(value) ~= nil and path ~= "palette" then
				walk(path, value)
			else
				eq(doc:find(path, 1, true) ~= nil, true, "the help does not mention " .. path)
			end
		end
	end
	walk("", require("honcho.config").options)
end

T["keeps lines within 80 columns"] = function()
	for number, line in ipairs(vim.split(doc, "\n", { plain = true })) do
		eq(vim.fn.strdisplaywidth(line) <= 80, true, "line " .. number .. " is wider than 80 columns")
	end
end

return T
