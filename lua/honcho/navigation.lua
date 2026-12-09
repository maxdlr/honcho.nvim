local M = {}

---@param count integer
---@param is_selectable fun(idx: integer): boolean
---@param from integer
---@param step 1|-1
---@param cycle boolean
---@return integer? idx nil when no selectable entry lies in that direction
function M.next_selectable(count, is_selectable, from, step, cycle)
	for offset = 1, count do
		local idx = from + step * offset
		if cycle then
			idx = (idx - 1) % count + 1
		elseif idx < 1 or idx > count then
			return nil
		end
		if is_selectable(idx) then
			return idx
		end
	end
	return nil
end

---@param count integer
---@param is_selectable fun(idx: integer): boolean
---@param from integer
---@return integer? idx `from` itself when selectable; nil when nothing is
function M.nearest_selectable(count, is_selectable, from)
	if from >= 1 and from <= count and is_selectable(from) then
		return from
	end
	return M.next_selectable(count, is_selectable, from, 1, false)
		or M.next_selectable(count, is_selectable, from, -1, false)
end

return M
