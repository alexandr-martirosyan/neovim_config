-- Reading and writing JSON files; shared by the config's own code (tool installer, local AI).
local M = {}

---The JSON object or array in `path`, or nil when the file is missing or isn't valid JSON.
---@return table|nil
function M.read(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local text = f:read("*a")
	f:close()
	local ok, data = pcall(vim.json.decode, text)
	return ok and type(data) == "table" and data or nil
end

---Write `data` to `path` as JSON (errors when the file can't be written).
function M.write(path, data)
	local f = assert(io.open(path, "wb"))
	f:write(vim.json.encode(data))
	f:close()
end

return M
