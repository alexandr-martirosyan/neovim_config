-- The kinds of local AI server this config knows, and the address of each on a host. No network, no state.
-- (Also the one message helper every local_ai file uses.)
--
--   omlx_vllm   oMLX and vLLM both default to port 8000 (whichever runs answers). oMLX lists every model on
--               disk and loads on demand, so only models its /v1/models/status reports as loaded are used;
--               vLLM has no such endpoint and serves just its one model (plain /v1/models)
--   llama_cpp   llama.cpp `llama-server` (also llamafile / llama-swap, same port 8080)
--   lm_studio   LM Studio; only models it reports as loaded are used (JIT would load a downloaded one)
--   auto_local  the first running server above, or the one pinned with :LocalAI / <leader>il
local M = {}

M.list = {
	{ id = "omlx_vllm", name = "oMLX / vLLM", port = 8000, loaded_api = "/v1/models/status" },
	{ id = "llama_cpp", name = "llama.cpp", port = 8080 },
	{ id = "lm_studio", name = "LM Studio", port = 1234, loaded_api = "/api/v0/models" },
}
M.auto_id = "auto_local"

M.by_id = {}
for _, server in ipairs(M.list) do
	M.by_id[server.id] = server
end

---A message titled "Local AI".
function M.notify(msg, level)
	vim.notify(msg, level or vim.log.levels.INFO, { title = "Local AI" })
end

---True for the ids of the entries this config adds to Avante and CodeCompanion (the servers and auto_local).
---@return boolean
function M.is_local(id)
	return id == M.auto_id or M.by_id[id] ~= nil
end

---auto_local, then every server id (the provider / adapter names).
---@return string[]
function M.all_ids()
	local ids = { M.auto_id }
	for _, server in ipairs(M.list) do
		ids[#ids + 1] = server.id
	end
	return ids
end

-- "http://mac/" → "mac"; a bare IPv6 address gets brackets.
local function clean_host(host)
	host = host:gsub("^%a[%w+.-]*://", ""):gsub("/+$", "")
	if select(2, host:gsub(":", "")) > 1 and not host:find("^%[") then
		host = "[" .. host .. "]"
	end
	return host
end

---Base address of `server` on host `place` (no trailing slash), or nil when that host doesn't offer it.
---A host has an `address` (every server on its usual port), a `url` for one server (`tool` says which) or `urls`.
function M.url(place, server)
	if type(place.urls) == "table" then
		local url = place.urls[server.id]
		return type(url) == "string" and (url:gsub("/+$", "")) or nil
	end
	if type(place.url) == "string" then
		return place.tool == server.id and (place.url:gsub("/+$", "")) or nil
	end
	return ("http://%s:%d"):format(clean_host(place.address), server.port)
end

---True when `url` points at this computer (127.x, localhost, [::1]).
function M.on_this_computer(url)
	return url:match("^%a+://127%.") ~= nil
		or url:match("^%a+://localhost[:/]") ~= nil
		or url:match("^%a+://%[::1%]") ~= nil
end

return M
