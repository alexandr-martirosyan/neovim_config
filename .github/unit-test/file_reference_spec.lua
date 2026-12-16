-- File references in AI chats (lua/alexander/plugins/ai/avante/file_reference.lua): `gR` in Avante, CodeCompanion's
-- "go to file". Real windows and buffers in this headless Neovim.
local M_NAME = "alexander.plugins.ai.avante.file_reference"

local function fresh()
	T.fresh(M_NAME)
	vim.cmd("silent! only | silent! %bwipeout!")
	return require(M_NAME)
end

local function scratch(ft, buftype)
	local buf = vim.api.nvim_create_buf(true, false)
	vim.bo[buf].filetype = ft or ""
	vim.bo[buf].buftype = buftype or ""
	return buf
end

describe("file references", function()
	it("tells normal file windows from tool windows", function()
		local fr = fresh()
		local win = vim.api.nvim_get_current_win()
		T.ok(fr.is_regular_edit_window(win))
		for _, ft in ipairs({
			"neo-tree",
			"oil",
			"trouble",
			"qf",
			"alpha",
			"lazy",
			"mason",
			"Avante",
			"AvanteInput",
			"codecompanion",
			"kulala_ui",
		}) do
			vim.api.nvim_win_set_buf(win, scratch(ft))
			T.ok(not fr.is_regular_edit_window(win), ft)
		end
		vim.api.nvim_win_set_buf(win, scratch("lua", "nofile"))
		T.ok(not fr.is_regular_edit_window(win))
		local float =
			vim.api.nvim_open_win(scratch("lua"), false, { relative = "editor", row = 1, col = 1, width = 5, height = 2 })
		T.ok(not fr.is_regular_edit_window(float))
		vim.api.nvim_win_close(float, true)
		T.ok(not fr.is_regular_edit_window(float)) -- closed
	end)

	it("reads file references in the forms AI tools write", function()
		local fr = fresh()
		local home = vim.fn.expand("~")
		local cases = {
			{ "src/a.lua", { path = "src/a.lua", line = 1, column = 1 } },
			{ "src/a.lua:12", { path = "src/a.lua", line = 12, column = 1 } },
			{ "src/a.lua:12:5", { path = "src/a.lua", line = 12, column = 5 } },
			{ "src/a.lua#L7-L9", { path = "src/a.lua", line = 7, column = 1 } },
			{ "<src/a.lua:3>", { path = "src/a.lua", line = 3, column = 1 } },
			{ "`src/a.lua`,", { path = "src/a.lua", line = 1, column = 1 } },
			{ '"src/a.lua";', { path = "src/a.lua", line = 1, column = 1 } },
			{ "(src/a.lua)", { path = "src/a.lua", line = 1, column = 1 } },
			{ "[src/a.lua]", { path = "src/a.lua", line = 1, column = 1 } },
			{ "  ~/x.lua:2  ", { path = home .. "/x.lua", line = 2, column = 1 } },
			{ "C:\\proj\\a.lua:12", { path = "C:\\proj\\a.lua", line = 12, column = 1 } },
			{ "C:\\proj\\a.lua:12:3", { path = "C:\\proj\\a.lua", line = 12, column = 3 } },
		}
		for _, c in ipairs(cases) do
			T.eq(fr.parse_target(c[1]), c[2], c[1])
		end
		T.eq(fr.parse_target("https://example.com/a.lua"), nil)
		T.eq(fr.parse_target("file:///tmp/a.lua:4").path, "/tmp/a.lua")
		-- Neovim 0.12 still has the old function name
		T.stub(vim.fn, "has", function(f)
			return f == "nvim-0.13" and 0 or 1
		end)
		T.eq(fr.parse_target("file:///tmp/b.lua").path, "/tmp/b.lua")
	end)

	it("knows absolute paths on every system", function()
		local fr = fresh()
		for _, p in ipairs({ "/x/a.lua", "C:\\x\\a.lua", "c:/x/a.lua", "\\\\server\\share\\a.lua" }) do
			T.ok(fr.is_absolute(p), p)
		end
		for _, p in ipairs({ "a.lua", "src/a.lua", "C:a.lua", "./a.lua", "~x" }) do
			T.ok(not fr.is_absolute(p), p)
		end
	end)

	it("finds the file: absolute, from the current folder, the project root or next to an open file", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/.git/HEAD", "ref")
		T.write(root .. "/src/deep/b.lua", "b")
		T.write(root .. "/top.lua", "top")
		T.write(root .. "/src/deep/near.lua", "near")
		vim.cmd.edit(vim.fn.fnameescape(root .. "/src/deep/b.lua"))
		T.same_file(fr.resolve_path(root .. "/top.lua"), root .. "/top.lua")
		T.same_file(fr.resolve_path("top.lua"), root .. "/top.lua") -- project root of the open file
		T.same_file(fr.resolve_path("near.lua"), root .. "/src/deep/near.lua") -- next to the open file
		local cwd = vim.fn.getcwd()
		vim.cmd.cd(vim.fn.fnameescape(root .. "/src"))
		T.same_file(fr.resolve_path("deep/near.lua"), root .. "/src/deep/near.lua") -- current folder
		vim.cmd.cd(vim.fn.fnameescape(cwd))
		T.eq(fr.resolve_path("missing.lua"), nil)
		-- a folder is not a file, also while a file inside it is open (bufnr() would match part of the name)
		T.eq(fr.resolve_path(root .. "/src"), nil)
		T.eq(fr.resolve_path(root .. "/src/deep/b"), nil) -- part of an open file's name
		-- a named buffer that isn't saved yet is a valid target
		vim.cmd.edit(vim.fn.fnameescape(root .. "/new.lua"))
		T.same_file(vim.fn.fnamemodify(fr.resolve_path(root .. "/new.lua"), ":h"), root)
		-- a window without a file name adds nothing
		vim.cmd("vnew")
		T.eq(fr.resolve_path("nothing.lua"), nil)
	end)

	it("finds the project root by package.json, Cargo.toml or pyproject.toml too, and returns full paths", function()
		local fr = fresh()
		for _, marker in ipairs({ "package.json", "Cargo.toml", "pyproject.toml" }) do
			local root = vim.fn.resolve(T.tmpdir())
			T.write(root .. "/" .. marker, "")
			T.write(root .. "/deep/inner/x.lua", "x")
			T.write(root .. "/top.lua", "top")
			vim.cmd.edit(vim.fn.fnameescape(root .. "/deep/inner/x.lua"))
			local found = fr.resolve_path("top.lua")
			T.same_file(found, root .. "/top.lua")
			T.ok(fr.is_absolute(found), marker .. ": " .. tostring(found))
			vim.cmd("silent! %bwipeout!")
		end
	end)

	it("opens the file in an editing window, never in the chat window", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/a.lua", "line1\nline two\nline3\n")
		T.write(root .. "/b.lua", "b\n")
		local edit_win = vim.api.nvim_get_current_win()
		vim.cmd.edit(vim.fn.fnameescape(root .. "/b.lua"))
		vim.cmd("vsplit")
		local chat = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(chat, scratch("Avante", "nofile"))
		local win = fr.open_file(root .. "/a.lua:2:6")
		T.eq(win, edit_win)
		T.eq(vim.api.nvim_get_current_win(), edit_win)
		T.same_file(vim.api.nvim_buf_get_name(0), root .. "/a.lua")
		T.eq(vim.api.nvim_win_get_cursor(0), { 2, 5 })
		-- already shown: that window is used; line and column are kept inside the file
		vim.api.nvim_set_current_win(chat)
		T.eq(fr.open_file(root .. "/a.lua", 99, 99), edit_win)
		T.eq(vim.api.nvim_win_get_cursor(edit_win), { 3, 4 }) -- last line, last column
		local notes = T.notifications()
		T.eq(fr.open_file(root .. "/none.lua"), nil)
		T.eq(notes[1].msg, "No readable file reference: " .. root .. "/none.lua")
		T.eq(fr.open_file("https://x/y"), nil)
	end)

	it("uses the previous window, another one, or a new split", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/a.lua", "a\n")
		T.write(root .. "/b.lua", "b\n")
		-- previous window (wincmd p) is a normal one
		local first = vim.api.nvim_get_current_win()
		vim.cmd("vsplit")
		local chat = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(chat, scratch("codecompanion", "nofile"))
		vim.api.nvim_set_current_win(first)
		vim.api.nvim_set_current_win(chat)
		T.eq(fr.open_file(root .. "/a.lua"), first)
		-- the previous window is a tool window: another normal window is used
		vim.cmd("silent! only")
		vim.api.nvim_win_set_buf(0, scratch("neo-tree", "nofile"))
		local tree = vim.api.nvim_get_current_win()
		vim.cmd("vsplit")
		local other = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(other, scratch(""))
		vim.cmd("vsplit")
		local chat2 = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(chat2, scratch("Avante", "nofile"))
		vim.api.nvim_set_current_win(tree)
		vim.api.nvim_set_current_win(chat2)
		T.eq(fr.open_file(root .. "/b.lua"), other)
		-- no normal window at all: a new split
		vim.cmd("silent! only")
		vim.api.nvim_win_set_buf(0, scratch("Avante", "nofile"))
		local before = #vim.api.nvim_tabpage_list_wins(0)
		fr.open_file(root .. "/a.lua")
		T.eq(#vim.api.nvim_tabpage_list_wins(0), before + 1)
		T.same_file(vim.api.nvim_buf_get_name(0), root .. "/a.lua")
	end)

	it("prefers the window already showing the file, then the previous window, over other windows", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/a.lua", "a\n")
		T.write(root .. "/b.lua", "b\n")
		-- layout, left to right: A (b.lua) | B (a.lua) | chat
		local a_win = vim.api.nvim_get_current_win()
		vim.cmd.edit(vim.fn.fnameescape(root .. "/b.lua"))
		vim.cmd("rightbelow vsplit")
		local b_win = vim.api.nvim_get_current_win()
		vim.cmd.edit(vim.fn.fnameescape(root .. "/a.lua"))
		vim.cmd("rightbelow vsplit")
		local chat = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(chat, scratch("Avante", "nofile"))
		vim.api.nvim_set_current_win(a_win)
		vim.api.nvim_set_current_win(chat) -- previous window: A
		T.eq(fr.open_file(root .. "/a.lua"), b_win) -- shown in B
		vim.api.nvim_set_current_win(b_win)
		vim.api.nvim_set_current_win(chat) -- previous window: B
		vim.api.nvim_win_set_buf(b_win, vim.fn.bufadd(root .. "/b.lua"))
		vim.api.nvim_win_set_buf(a_win, scratch(""))
		local c = root .. "/c.lua"
		T.write(c, "c\n")
		T.eq(fr.open_file(c), b_win) -- not shown anywhere: the previous window, not the first one
		-- the previous window is a tool window: the first normal window other than the current one
		vim.api.nvim_win_set_buf(b_win, scratch("trouble", "nofile"))
		vim.api.nvim_set_current_win(b_win)
		vim.api.nvim_set_current_win(chat)
		T.eq(fr.open_file(root .. "/a.lua"), a_win)
	end)

	it("opens folds at the target line", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/f.lua", "1\n2\n3\n4\n5\n6\n")
		vim.cmd.edit(vim.fn.fnameescape(root .. "/f.lua"))
		vim.wo.foldmethod = "manual"
		vim.cmd("2,5fold")
		T.ok(vim.fn.foldclosed(4) ~= -1)
		vim.cmd("vsplit")
		vim.api.nvim_win_set_buf(0, scratch("Avante", "nofile"))
		vim.cmd("wincmd p | wincmd p")
		local win = fr.open_file(root .. "/f.lua:4")
		vim.api.nvim_win_call(win, function()
			T.eq(vim.fn.foldclosed(4), -1)
		end)
	end)

	it("doesn't replace an unsaved buffer when 'hidden' is off", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		T.write(root .. "/a.lua", "a\n")
		T.stub(vim.o, "hidden", false)
		local win = vim.api.nvim_get_current_win()
		local buf = scratch("lua")
		vim.api.nvim_win_set_buf(win, buf)
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "unsaved" })
		vim.cmd("vsplit")
		local chat = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(chat, scratch("Avante", "nofile"))
		vim.api.nvim_set_current_win(win)
		vim.api.nvim_set_current_win(chat)
		local opened = fr.open_file(root .. "/a.lua")
		T.ok(opened ~= win and opened ~= chat)
		T.eq(vim.api.nvim_win_get_buf(win), buf)
		vim.bo[buf].modified = false
		-- an unchanged buffer is simply replaced (no new split)
		local wins = #vim.api.nvim_tabpage_list_wins(0)
		vim.api.nvim_set_current_win(win)
		vim.api.nvim_set_current_win(chat)
		T.write(root .. "/b.lua", "b\n")
		T.eq(fr.open_file(root .. "/b.lua"), win)
		T.eq(#vim.api.nvim_tabpage_list_wins(0), wins)
	end)

	it("opens the reference nearest to the cursor", function()
		local fr = fresh()
		local root = vim.fn.resolve(T.tmpdir())
		for _, n in ipairs({ "one", "two", "three", "four", "five" }) do
			T.write(root .. "/" .. n .. ".lua", n .. "\n")
		end
		local opened = {}
		T.stub(fr, "open_file", function(text)
			opened[#opened + 1] = text
		end)
		vim.cmd("enew")
		local line = ('see [x](%s/one.lua) and <%s/two.lua> or `%s/three.lua` or "%s/four.lua" %s/five.lua:1'):format(
			root,
			root,
			root,
			root,
			root
		)
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
		for name, col in pairs({
			one = 10,
			two = line:find("two") + 1,
			three = line:find("three"),
			four = line:find("four"),
		}) do
			vim.api.nvim_win_set_cursor(0, { 1, col })
			fr.open_under_cursor()
			T.has(opened[#opened], "/" .. name .. ".lua")
		end
		vim.api.nvim_win_set_cursor(0, { 1, #line - 1 })
		fr.open_under_cursor()
		T.eq(opened[#opened], root .. "/five.lua:1")
		vim.api.nvim_win_set_cursor(0, { 1, 0 }) -- "see": nearest is the link
		fr.open_under_cursor()
		T.has(opened[#opened], "/one.lua")
		-- the edges of each reference count as "on" it
		local function line_at(text, col)
			vim.api.nvim_buf_set_lines(0, 0, -1, false, { text })
			vim.api.nvim_win_set_cursor(0, { 1, col - 1 })
			fr.open_under_cursor()
			return opened[#opened]
		end
		local two, one = root .. "/two.lua", root .. "/one.lua"
		local text = one .. " " .. two
		T.eq(line_at(text, #one + 2), two) -- first character of the second reference
		T.eq(line_at(text, #one), one) -- last character of the first one
		for _, wrap in ipairs({ { "<", ">" }, { "`", "`" }, { '"', '"' }, { "[x](", ")" } }) do
			local ref = wrap[1] .. two .. wrap[2]
			local l = one .. " " .. ref
			T.has(line_at(l, #l), "/two.lua") -- the closing mark
			T.has(line_at(l, #one + 2), "/two.lua") -- the opening mark
		end
		-- paths with spaces only work inside quotes, backticks, <…> and links
		local spaced = root .. "/dir with space/s.lua"
		T.write(spaced, "s\n")
		for _, wrap in ipairs({ { "<", ">" }, { "`", "`" }, { '"', '"' }, { "[x](", ")" } }) do
			local l = "see " .. wrap[1] .. spaced .. wrap[2]
			T.eq(line_at(l, 8), spaced, wrap[1])
		end
		local notes = T.notifications()
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { "no files here" })
		fr.open_under_cursor()
		T.eq(notes[1].msg, "No readable file reference found on this line")
		vim.cmd("silent! %bwipeout!")
	end)
end)
