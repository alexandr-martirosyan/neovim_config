-- Install, update and uninstall our copies. Several tools run at the same time (at most MAX_JOBS); a message sums
-- up the result, details go to the log (:ToolsLog). Mason's and the system's copies are never changed.
local util = require("alexander.tools.util")
local platform = require("alexander.tools.platform")
local sources = require("alexander.tools.sources")
local status = require("alexander.tools.status")
local launchers = require("alexander.tools.launchers")
local list = require("alexander.tools.list")

local M = {}

local MAX_JOBS = 4

-- Run `task(tool, done)` for each tool, at most MAX_JOBS at a time, then `finish(results)`.
local function each(tools, task, finish)
	local queue, results, running = vim.deepcopy(tools), {}, 0
	local function next_job()
		while running < MAX_JOBS and #queue > 0 do
			local tool = table.remove(queue, 1)
			running = running + 1
			task(tool, function(result)
				results[#results + 1] = { tool = tool, result = result }
				running = running - 1
				vim.schedule(next_job)
			end)
		end
		if running == 0 and #queue == 0 and finish then
			local f = finish
			finish = nil
			vim.schedule(function()
				f(results)
			end)
		end
	end
	next_job()
end

-- After a change: start new language servers without a restart, and redraw the :Tools window if it is open.
local function after_change()
	vim.schedule(function()
		local ok, lsp_bridge = pcall(require, "alexander.plugins.diagnostics.lsp.mason-lspconfig")
		if ok and lsp_bridge.enable_found then
			lsp_bridge.enable_found()
		end
		local window = package.loaded["alexander.tools.window"]
		if window then
			window.refresh()
		end
	end)
end

local function install_one(tool, done)
	local source = sources.for_tool(tool)
	local missing = platform.missing(source.needs(tool))
	if #missing > 0 then
		local hints = vim.tbl_map(function(p)
			return p .. " (" .. platform.hint(p) .. ")"
		end, missing)
		return done("needs " .. table.concat(hints, ", "))
	end
	util.log("install " .. tool.name .. " from " .. source.name)
	source.install(tool, function(err, result)
		if err then
			util.log(tool.name .. ": " .. err)
			return done(err)
		end
		local receipt = { source = source.name, version = result.version, bins = result.bins }
		util.write_json(vim.fs.joinpath(util.pkg_dir(tool), "receipt.json"), receipt)
		launchers.link(tool, receipt)
		done(nil, receipt.version)
	end)
end

local function report(verb, results)
	local ok, failed = {}, {}
	for _, r in ipairs(results) do
		if r.result == nil or type(r.result) == "table" then
			ok[#ok + 1] = r.tool.name
		else
			failed[#failed + 1] = r.tool.name .. ": " .. r.result
		end
	end
	if #failed > 0 then
		util.notify(
			("%s: %d done, %d failed\n%s\n(details: :ToolsLog)"):format(verb, #ok, #failed, table.concat(failed, "\n")),
			vim.log.levels.WARN
		)
	else
		util.notify(("%s: %d done (%s)"):format(verb, #ok, table.concat(ok, ", ")))
	end
	after_change()
end

---Recipes for the given names (unknown names are reported).
local function resolve(names)
	local by_name = {}
	for _, tool in ipairs(list) do
		by_name[tool.name] = tool
	end
	local tools, unknown = {}, {}
	for _, name in ipairs(names) do
		if by_name[name] then
			tools[#tools + 1] = by_name[name]
		else
			unknown[#unknown + 1] = name
		end
	end
	if #unknown > 0 then
		util.notify("Unknown tool(s): " .. table.concat(unknown, ", ") .. " (see :Tools)", vim.log.levels.WARN)
	end
	return tools
end

---Install our copy of the named tools; no names: of every tool that isn't ours yet (even where Mason or the system has
---one). `missing_only`: only tools found nowhere (not ours, not Mason's, not the system's).
function M.install(names, missing_only)
	local tools = {}
	if names and #names > 0 then
		tools = resolve(names)
	else
		for _, tool in ipairs(list) do
			local st = status.status(tool)
			if status.available(tool) and not (missing_only and st.active or st.own) then
				tools[#tools + 1] = tool
			end
		end
	end
	if #tools == 0 then
		return util.notify(
			missing_only and "Nothing missing. (:ToolsInstall installs our copy of tools found in Mason/system.)"
				or "All tools already use our copy."
		)
	end
	util.notify("Installing: " .. table.concat(
		vim.tbl_map(function(t)
			return t.name
		end, tools),
		", "
	))
	each(tools, function(tool, done)
		install_one(tool, function(err)
			done(err)
		end)
	end, function(results)
		report("Install", results)
	end)
end

---Update our copies to the newest version (other copies are only reported).
function M.update(names)
	local tools = (names and #names > 0) and resolve(names) or list
	local ours, others = {}, {}
	for _, tool in ipairs(tools) do
		local st = status.status(tool)
		if st.own then
			ours[#ours + 1] = tool
		elseif st.active then
			others[#others + 1] = tool.name .. " (" .. st.active .. ")"
		end
	end
	if #others > 0 then
		util.notify(
			"Not updated here (managed by Mason or the system; :ToolsInstall <name> installs our copy):\n"
				.. table.concat(others, ", ")
		)
	end
	if #ours == 0 then
		return
	end
	local updated = {}
	each(ours, function(tool, done)
		local current = status.receipt(tool).version
		sources.for_tool(tool).latest(tool, function(latest, err)
			if not latest then
				return done("couldn't check the newest version: " .. tostring(err))
			end
			if latest == current then
				return done()
			end
			install_one(tool, function(install_err, version)
				if not install_err then
					updated[#updated + 1] = ("%s %s → %s"):format(tool.name, current, version)
				end
				done(install_err)
			end)
		end)
	end, function(results)
		if #updated > 0 then
			util.notify("Updated:\n" .. table.concat(updated, "\n"))
		end
		local failed = vim.tbl_filter(function(r)
			return type(r.result) == "string"
		end, results)
		if #failed > 0 then
			report("Update", results)
		elseif #updated == 0 then
			util.notify("All our tools are up to date.")
		end
		after_change()
	end)
end

---Remove our copies (Mason/system copies are not touched).
function M.uninstall(names)
	for _, tool in ipairs(resolve(names or {})) do
		local function remove()
			launchers.remove(tool)
			vim.fn.delete(util.pkg_dir(tool), "rf")
			util.notify("Removed our copy of " .. tool.name)
			after_change()
		end
		local source = sources.for_tool(tool)
		if not status.receipt(tool) then
			util.notify(tool.name .. ": no copy of ours installed")
		elseif source.uninstall then
			source.uninstall(tool, vim.schedule_wrap(remove))
		else
			remove()
		end
	end
end

return M
