-- :LocalAI and its menus: pick the server auto_local uses, pick or add hosts, enter a key, show the status.
local servers = require("alexander.plugins.ai.local_ai.servers")
local hosts = require("alexander.plugins.ai.local_ai.hosts")
local models = require("alexander.plugins.ai.local_ai.models")

local M = {}

local function is_link(text)
	return text:match("^%a[%w+.-]*://") ~= nil
end

---Pick which server auto_local uses this session (or go back to automatic).
function M.pick()
	models.forget()
	local pinned = models.pinned()
	local items = { { id = nil, label = "Auto: first running tool" .. (pinned and "" or "  (current)") } }
	for _, server in ipairs(servers.list) do
		local label = server.name .. "  ✗ not reachable"
		for _, place in ipairs(hosts.places()) do
			local list = servers.url(place, server) and models.list(place, server)
			if list then
				label = models.where(place, server)
					.. (
						#list == 0 and "  ✗ no model loaded"
						or (
							"  ✓ "
							.. (models.chosen(server.id) or list[1])
							.. (#list > 1 and (" (+" .. (#list - 1) .. " more)") or "")
						)
					)
				if #list > 0 then
					break
				end
			end
		end
		items[#items + 1] = { id = server.id, label = label .. (pinned == server.id and "  (current)" or "") }
	end
	vim.ui.select(items, {
		prompt = ("Local AI for auto_local (CodeCompanion inline/cmd/background) — host: %s"):format(hosts.mode()),
		format_item = function(item)
			return item.label
		end,
	}, function(item)
		if not item then
			return
		end
		if not item.id then
			models.pin(nil)
			return servers.notify("Local AI: automatic (first running tool).")
		end
		local server, _, place = models.resolve(item.id)
		local list = server and models.list(place, server)
		if not list or #list == 0 then
			return servers.notify(models.unavailable_message(item.id) .. " Keeping the current choice.", vim.log.levels.WARN)
		end
		local function use(model)
			models.pin(server.id, model)
			servers.notify(("Local AI: %s, model %s."):format(models.where(place, server), model))
		end
		if #list == 1 then
			return use(list[1])
		end
		vim.ui.select(list, { prompt = server.name .. " model:" }, function(model)
			if model then
				use(model)
			end
		end)
	end)
end

---Text for :LocalAI status (asks every server).
function M.status()
	local current = hosts.mode()
	local lines =
		{ "Local AI host: " .. (current == "auto" and "auto (this computer, then the listed hosts)" or current) }
	for _, place in ipairs(vim.list_extend({ hosts.this_computer }, hosts.list())) do
		local tried = current == "auto" or current == place.name
		lines[#lines + 1] = (place == hosts.this_computer and "this computer" or place.name)
			.. (tried and "" or "  (not used now)")
		for _, server in ipairs(servers.list) do
			if servers.url(place, server) then
				local list = models.list(place, server, true)
				local state = "not reachable"
				if list then
					state = #list == 0 and "no model loaded" or ("✓ " .. list[1])
				end
				lines[#lines + 1] = ("  %s — %s"):format(models.where(place, server), state)
			end
		end
		if hosts.key_for(place) then
			lines[#lines + 1] = "  (API key set)"
		end
	end
	return table.concat(lines, "\n")
end

-- Ask for a new host's name and address (and, for a link, which server is behind it), then add it.
local function ask_new_host()
	vim.ui.input({ prompt = "Host name (e.g. mac): " }, function(name)
		if not name or name == "" then
			return
		end
		vim.ui.input({ prompt = "Address (name or IP) or link (https://…): " }, function(target)
			if not target or target == "" then
				return
			elseif not is_link(target) then
				return hosts.add(name, target)
			end
			vim.ui.select(servers.list, {
				prompt = "Which server is behind that link?",
				format_item = function(server)
					return server.name
				end,
			}, function(server)
				if server then
					hosts.add(name, target, server.id)
				end
			end)
		end)
	end)
end

---Pick the host: auto, this computer or a listed one (remembered on this machine); or add / edit hosts.
function M.host_picker()
	local current = hosts.mode()
	local items = {
		{ mode = "auto", label = "Auto: this computer, then each listed host" },
		{ mode = "local", label = "This computer" },
	}
	for _, h in ipairs(hosts.list()) do
		local target = h.address or h.url or table.concat(vim.tbl_keys(h.urls or {}), ", ")
		items[#items + 1] = { mode = h.name, label = ("%s  (%s)"):format(h.name, target) }
	end
	items[#items + 1] = { action = "add", label = "Add a host…" }
	items[#items + 1] = { action = "edit", label = "Edit local-ai.json" }
	vim.ui.select(items, {
		prompt = "Local AI host:",
		format_item = function(item)
			return item.label .. (item.mode == current and "  (current)" or "")
		end,
	}, function(item)
		if not item then
			return
		elseif item.action == "edit" then
			return hosts.edit()
		elseif item.action == "add" then
			return ask_new_host()
		end
		hosts.save_mode(item.mode)
		servers.notify(M.status())
	end)
end

---Enter a key for a host for this session only (not saved anywhere).
function M.set_key(name)
	local function ask(host)
		local key = vim.fn.inputsecret(("API key for %s (this session only): "):format(host))
		if key ~= "" then
			hosts.set_session_key(host, key)
			servers.notify("Key set for " .. host .. " (until Neovim closes).")
		end
	end
	if name then
		return ask(name)
	end
	local names = { "local" }
	for _, h in ipairs(hosts.list()) do
		names[#names + 1] = h.name
	end
	vim.ui.select(names, { prompt = "Key for which host?" }, function(choice)
		if choice then
			ask(choice)
		end
	end)
end

local USAGE = ":LocalAI | :LocalAI host [auto | local | <name> | add <name> <address|link> [tool] | remove <name> | edit]"
	.. " | :LocalAI status | :LocalAI key [<host>]"

---`:LocalAI …` (see USAGE).
function M.command(args)
	local cmd, sub = args[1], args[2]
	if cmd == nil then
		return M.pick()
	elseif cmd == "status" then
		return servers.notify(M.status())
	elseif cmd == "key" then
		return M.set_key(sub)
	elseif cmd == "host" then
		if sub == nil then
			return M.host_picker()
		elseif sub == "add" and args[3] and args[4] then
			return hosts.add(args[3], args[4], args[5])
		elseif sub == "remove" and args[3] then
			return hosts.remove(args[3])
		elseif sub == "edit" then
			return hosts.edit()
		elseif sub == "auto" or hosts.find(sub) then
			hosts.save_mode(sub)
			return servers.notify(M.status())
		end
		return servers.notify("Unknown host " .. sub .. ". " .. USAGE, vim.log.levels.WARN)
	end
	servers.notify(USAGE, vim.log.levels.WARN)
end

---Completion for :LocalAI.
function M.complete(arg_lead, cmd_line)
	local words = vim.split(cmd_line, "%s+")
	local n = #words -- the word being completed is words[n]
	local names = vim.tbl_map(function(h)
		return h.name
	end, hosts.list())
	local choices = {}
	if n == 2 then
		choices = { "host", "status", "key" }
	elseif words[2] == "host" and n == 3 then
		choices = vim.list_extend({ "auto", "local", "add", "remove", "edit" }, names)
	elseif words[2] == "host" and words[3] == "remove" and n == 4 then
		choices = names
	elseif words[2] == "host" and words[3] == "add" and n == 6 then
		choices = vim.tbl_keys(servers.by_id)
	elseif words[2] == "key" and n == 3 then
		choices = vim.list_extend({ "local" }, names)
	end
	return vim.tbl_filter(function(choice)
		return choice:find(arg_lead, 1, true) == 1
	end, choices)
end

return M
