-- lua/alexander/configs/autocmds.lua: big-file protection, the `nvim <folder>` cleanup, highlights, start folder.
-- The file runs once per test (it sets up its autocommands when loaded), with Neovim's start arguments faked.
local FILE = vim.fs.joinpath(T.root, "lua/alexander/configs/autocmds.lua")

-- Load autocmds.lua as if Neovim was started with `args`.
local function load(args)
	args = args or {}
	T.stub(vim.fn, "argc", function()
		return #args
	end)
	T.stub(vim.fn, "argv", function(i)
		if i == nil then
			return args
		end
		return args[i + 1] or ""
	end)
	vim.cmd("silent! only | silent! %bwipeout!")
	vim.cmd("filetype on") -- as in a normal start (-u NONE leaves it off)
	dofile(FILE)
	vim.fn.argc, vim.fn.argv = vim.fn.argc, vim.fn.argv
end

local function big_file(dir, name, text)
	return T.write(vim.fs.joinpath(dir, name), text)
end

describe("autocmds", function()
	it("stops comment leaders from continuing on new lines", function()
		load()
		vim.cmd("enew")
		vim.bo.formatoptions = "jcroql"
		vim.api.nvim_exec_autocmds("BufEnter", { buffer = 0 })
		T.eq(vim.bo.formatoptions, "jql")
	end)

	it("sets the separator and pill colours again after a colour scheme change", function()
		load()
		vim.api.nvim_set_hl(0, "WinSeparator", { fg = "#000000" })
		vim.api.nvim_exec_autocmds("ColorScheme", {})
		T.eq(vim.api.nvim_get_hl(0, { name = "WinSeparator" }).fg, 0x6e738d)
		T.eq(vim.api.nvim_get_hl(0, { name = "NeoTreeWinSeparator" }).fg, 0x6e738d)
		T.eq(vim.api.nvim_get_hl(0, { name = "BlinkCmpKindCopilot" }).fg, 0x6CC644)
		-- (CmpItemKindCopilot is no longer set: nvim-cmp was removed, 2026-12-14)
		T.eq(vim.api.nvim_get_hl(0, { name = "CmpItemKindCopilot" }), {})
		T.eq(vim.api.nvim_get_hl(0, { name = "LualineMessagePill" }).fg, 0xcad3f5)
		T.eq(vim.api.nvim_get_hl(0, { name = "LualineMessagePill" }).bg, 0x363a4f)
	end)

	it("treats huge files and minified files as big files, normal files as normal", function()
		load()
		local dir = T.tmpdir()
		local notes = T.notifications()
		local calls = {}
		T.stub(package.loaded, "ufo", {
			detach = function(buf)
				calls[#calls + 1] = "ufo"
			end,
		})
		T.stub(package.loaded, "ibl", {
			setup_buffer = function(buf, cfg)
				calls[#calls + 1] = "ibl:" .. tostring(cfg.enabled)
			end,
		})
		T.stub(package.loaded, "illuminate", {
			pause_buf = function()
				calls[#calls + 1] = "illuminate"
			end,
		})
		-- over 1.5 MB
		local huge = big_file(dir, "huge.lua", ("x = 1\n"):rep(300000))
		vim.cmd.edit(vim.fn.fnameescape(huge))
		T.eq(vim.bo.filetype, "bigfile")
		T.eq(notes[1].msg, "Big file (huge.lua): language features off for this buffer")
		T.eq(notes[1].level, vim.log.levels.WARN)
		T.eq({ vim.wo.foldmethod, vim.wo.conceallevel }, { "manual", 0 })
		T.wait(function()
			return vim.bo.syntax == "lua"
		end)
		T.eq(calls, { "ufo", "ibl:false", "illuminate" })
		-- :e and :e! keep the protection
		vim.cmd("edit!")
		T.eq(vim.bo.filetype, "bigfile")
		-- very long lines (minified)
		local minified = big_file(dir, "min.json", "[" .. ("1,"):rep(3000) .. "1]\n")
		vim.cmd.edit(vim.fn.fnameescape(minified))
		T.eq(vim.bo.filetype, "bigfile")
		-- a normal file
		local normal = big_file(dir, "normal.lua", "local x = 1\n")
		vim.cmd.edit(vim.fn.fnameescape(normal))
		T.eq(vim.bo.filetype, "lua")
		-- empty and new files are normal too
		vim.cmd.edit(vim.fn.fnameescape(big_file(dir, "empty.lua", "")))
		T.eq(vim.bo.filetype, "lua")
		vim.cmd.edit(vim.fn.fnameescape(dir .. "/new.lua"))
		T.eq(vim.bo.filetype, "lua")
		vim.cmd("silent! %bwipeout!")
	end)

	it("draws the line exactly at 1.5 MB and at an average of 1000 characters per line", function()
		load()
		T.notifications()
		local dir = T.tmpdir()
		local limit = 1.5 * 1024 * 1024
		local function ft_of(name, text)
			vim.cmd.edit(vim.fn.fnameescape(big_file(dir, name, text)))
			local ft = vim.bo.filetype
			vim.cmd("silent! %bwipeout!")
			return ft
		end
		local line = ("x"):rep(99) .. "\n" -- short lines: only the size counts
		T.eq(ft_of("at.txt", line:rep(limit / #line) .. ("y"):rep(limit % #line)), "text") -- exactly 1.5 MB
		T.eq(ft_of("over.txt", line:rep(limit / #line) .. ("y"):rep(limit % #line + 1)), "bigfile")
		-- one line: size - lines = characters per line on average
		T.eq(ft_of("avg.txt", ("z"):rep(1000) .. "\n"), "text") -- (1001 - 1) / 1 = 1000: not more
		T.eq(ft_of("avg2.txt", ("z"):rep(1001) .. "\n"), "bigfile")
	end)

	it("keeps big files working without the plugins, and when the buffer is gone", function()
		load()
		T.notifications()
		local dir = T.tmpdir()
		vim.cmd.edit(vim.fn.fnameescape(big_file(dir, "huge.txt", ("y\n"):rep(800000))))
		local buf = vim.api.nvim_get_current_buf()
		T.eq(vim.bo.filetype, "bigfile")
		vim.cmd("enew")
		vim.api.nvim_buf_delete(buf, { force = true })
		vim.wait(20) -- the scheduled step sees the buffer is gone
		vim.cmd("silent! %bwipeout!")
	end)

	it("detaches language servers from big files", function()
		load()
		local detached = {}
		T.stub(vim.lsp, "buf_detach_client", function(buf, id)
			detached[#detached + 1] = id
		end)
		vim.cmd("enew")
		vim.bo.filetype = "bigfile"
		vim.api.nvim_exec_autocmds("LspAttach", { buffer = 0, data = { client_id = 7 } })
		vim.cmd("enew")
		vim.api.nvim_exec_autocmds("LspAttach", { buffer = 0, data = { client_id = 8 } })
		T.wait(function()
			return #detached > 0
		end)
		vim.wait(20)
		T.eq(detached, { 7 })
		vim.cmd("silent! %bwipeout!")
	end)

	it("after `nvim <folder>`, drops the empty placeholder buffer once the first file opens", function()
		local dir = T.tmpdir()
		load({ dir })
		-- (Vim reuses an empty buffer for the next :edit, so neo-tree's leftover is made as a separate buffer here)
		local placeholder = vim.api.nvim_create_buf(true, false) -- unnamed, empty, listed, in no window
		local kept = vim.api.nvim_create_buf(true, false) -- empty but modified: kept
		vim.bo[kept].modified = true
		local shown = vim.api.nvim_create_buf(true, false) -- shown in a window: kept
		vim.cmd.edit(vim.fn.fnameescape(dir)) -- the folder's own buffer takes the window: not a file yet
		vim.cmd("vsplit")
		vim.api.nvim_win_set_buf(0, shown)
		vim.cmd("wincmd p")
		vim.cmd.edit(vim.fn.fnameescape(T.write(dir .. "/a.lua", "x")))
		vim.wait(20)
		T.ok(not vim.api.nvim_buf_is_valid(placeholder), "placeholder removed")
		T.ok(vim.api.nvim_buf_is_valid(kept) and vim.api.nvim_buf_is_valid(shown))
		-- runs only once: a later empty buffer stays
		local later = vim.api.nvim_create_buf(true, false)
		vim.cmd.edit(vim.fn.fnameescape(T.write(dir .. "/b.lua", "y")))
		vim.wait(20)
		T.ok(vim.api.nvim_buf_is_valid(later))
		vim.bo[kept].modified = false
		vim.cmd("silent! %bwipeout!")
	end)

	it("waits for a real file: special, unnamed and folder buffers don't trigger the cleanup", function()
		local dir = T.tmpdir()
		load({ dir })
		local placeholder = vim.api.nvim_create_buf(true, false)
		local special = vim.api.nvim_create_buf(true, false)
		vim.bo[special].buftype = "nofile"
		vim.api.nvim_buf_set_name(special, dir .. "/special")
		vim.cmd("vsplit")
		for _, buf in ipairs({ special, vim.api.nvim_create_buf(true, false) }) do
			vim.api.nvim_win_set_buf(0, buf)
			vim.wait(20)
			T.ok(vim.api.nvim_buf_is_valid(placeholder), "not yet")
		end
		vim.cmd.edit(vim.fn.fnameescape(dir))
		vim.wait(20)
		T.ok(vim.api.nvim_buf_is_valid(placeholder), "not for the folder")
		vim.cmd("silent! %bwipeout!")
	end)

	it("leaves buffers alone when Neovim didn't start in a folder, and removes its autocommand", function()
		load({ "file.lua" })
		local function cleanup_autocmds()
			return #vim.tbl_filter(function(a)
				return a.event == "BufEnter" and a.callback ~= nil and a.desc == nil and a.command == ""
			end, vim.api.nvim_get_autocmds({ group = "AlexanderEditor", event = "BufEnter" }))
		end
		local before = cleanup_autocmds()
		local empty = vim.api.nvim_create_buf(true, false)
		vim.cmd.edit(vim.fn.fnameescape(T.write(T.tmpdir() .. "/a.lua", "x")))
		vim.wait(20)
		T.ok(vim.api.nvim_buf_is_valid(empty))
		T.eq(cleanup_autocmds(), before - 1) -- the one-time cleanup removed itself
		vim.cmd("silent! %bwipeout!")
	end)

	it("makes the folder given at start the current folder", function()
		local cwd = vim.fn.getcwd()
		local dir = vim.fn.resolve(T.tmpdir())
		load({ dir })
		vim.api.nvim_exec_autocmds("VimEnter", { group = "AlexanderEditor" })
		T.same_file(vim.fn.getcwd(), dir)
		vim.cmd.cd(vim.fn.fnameescape(cwd))
		for _, arg in ipairs({ "missing-file.lua", T.write(T.tmpdir() .. "/a-file.lua", "x") }) do
			load({ arg })
			vim.v.errmsg = ""
			vim.api.nvim_exec_autocmds("VimEnter", { group = "AlexanderEditor" })
			T.eq(vim.fn.getcwd(), cwd)
			T.eq(vim.v.errmsg, "", arg)
		end
		load()
		vim.api.nvim_exec_autocmds("VimEnter", { group = "AlexanderEditor" })
		T.eq(vim.fn.getcwd(), cwd)
	end)
end)
