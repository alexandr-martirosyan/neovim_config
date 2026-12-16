-- neo-tree keeps window proportions (lua/alexander/plugins/neo-tree/keep-layout.lua). Real windows in a 161-column
-- headless Neovim; the "tree" is a window with filetype neo-tree, opened and closed the way neo-tree does it.
local M_NAME = "alexander.plugins.neo-tree.keep-layout"

local function fresh()
	T.fresh(M_NAME)
	vim.cmd("silent! tabonly | silent! only | silent! %bwipeout!")
	vim.o.columns, vim.o.lines = 161, 40
	return require(M_NAME)
end

local function widths()
	local out = {}
	for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if vim.api.nvim_win_get_config(w).relative == "" then
			out[#out + 1] = vim.api.nvim_win_get_width(w)
		end
	end
	return out
end

-- Two side-by-side windows, 70/30.
local function seventy_thirty()
	vim.cmd("vsplit")
	vim.cmd("wincmd l")
	vim.cmd("vertical resize 48")
	vim.cmd("wincmd h")
	T.eq(widths(), { 112, 48 })
end

local function open_tree(kl, position)
	position = position or "left"
	kl.before_open({ position = position })
	vim.cmd((position == "left" and "topleft" or "botright") .. " vertical 30 new")
	vim.bo.filetype = "neo-tree"
	local tree = vim.api.nvim_get_current_win()
	kl.after_open({ position = position, winid = tree })
	vim.wait(20)
	return tree
end

local function close_tree(kl, tree, position)
	kl.before_close({ position = position or "left" })
	vim.api.nvim_win_close(tree, true)
	kl.after_close({ position = position or "left" })
	vim.wait(20)
end

describe("neo-tree keep layout", function()
	it("shrinks every window by the same factor and restores the exact widths", function()
		local kl = fresh()
		seventy_thirty()
		local tree = open_tree(kl)
		T.eq(widths(), { 30, 90, 39 }) -- 130 free columns, still 70/30
		close_tree(kl, tree)
		T.eq(widths(), { 112, 48 })
	end)

	it("works for a tree on the right too", function()
		local kl = fresh()
		seventy_thirty()
		local tree = open_tree(kl, "right")
		T.eq(widths(), { 90, 39, 30 })
		close_tree(kl, tree, "right")
		T.eq(widths(), { 112, 48 })
	end)

	it("measures split columns in the tree's row", function()
		local kl = fresh()
		seventy_thirty()
		vim.cmd("wincmd l | split | wincmd h") -- the right side is two windows on top of each other
		local tree = open_tree(kl)
		T.eq(#widths(), 4)
		close_tree(kl, tree)
		T.eq(widths(), { 112, 48, 48 })
	end)

	it("keeps proportions changed while the tree was open", function()
		local kl = fresh()
		seventy_thirty()
		local tree = open_tree(kl)
		local wins = vim.api.nvim_tabpage_list_wins(0)
		vim.api.nvim_win_set_width(wins[2], 64) -- 50/50 of the 130 free columns
		close_tree(kl, tree)
		local w = widths()
		T.eq(#w, 2)
		T.ok(math.abs(w[1] - w[2]) <= 2, vim.inspect(w))
	end)

	it("restores after the tree is closed with :q (no neo-tree close event)", function()
		local kl = fresh()
		seventy_thirty()
		local tree = open_tree(kl)
		vim.api.nvim_set_current_win(tree)
		vim.cmd("quit")
		vim.wait(50)
		T.eq(widths(), { 112, 48 })
	end)

	it("leaves fixed-width windows (AI sidebars) alone", function()
		local kl = fresh()
		seventy_thirty()
		vim.cmd("botright vertical 20 new")
		vim.wo.winfixwidth = true
		local fixed = vim.api.nvim_get_current_win()
		vim.cmd("wincmd t")
		local tree = open_tree(kl)
		T.eq(vim.api.nvim_win_get_width(fixed), 20)
		close_tree(kl, tree)
		T.eq(vim.api.nvim_win_get_width(fixed), 20)
	end)

	it("gives the space back only to the tree's row when a full-width split was added", function()
		local kl = fresh()
		seventy_thirty()
		local tree = open_tree(kl)
		local row_wins = vim.tbl_filter(function(w)
			return w ~= tree
		end, vim.api.nvim_tabpage_list_wins(0))
		vim.cmd("botright split") -- like <leader>sD: the tree's row is now inside a column
		local bottom = vim.api.nvim_get_current_win()
		local bottom_width = vim.api.nvim_win_get_width(bottom)
		close_tree(kl, tree)
		T.eq(vim.api.nvim_win_get_width(bottom), bottom_width)
		-- the windows of the tree's row get the exact widths back
		T.eq(vim.tbl_map(vim.api.nvim_win_get_width, row_wins), { 112, 48 })
	end)

	it("ignores trees that aren't sidebars, floating windows and windows that went away", function()
		local kl = fresh()
		seventy_thirty()
		kl.before_open({ position = "float" })
		kl.after_open({ position = "float", winid = 1000 })
		kl.before_close({ position = "float" })
		kl.after_close({ position = "float" })
		T.eq(widths(), { 112, 48 })
		-- a floating window is never resized
		local float = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, {
			relative = "editor",
			row = 1,
			col = 1,
			width = 10,
			height = 3,
		})
		local tree = open_tree(kl)
		close_tree(kl, tree)
		T.eq(vim.api.nvim_win_get_width(float), 10)
		vim.api.nvim_win_close(float, true)
		-- the tree closes before it was measured: nothing to restore
		kl.before_open({ position = "left" })
		kl.after_open({ position = "left", winid = nil })
		kl.after_close({ position = "left" })
		T.eq(widths(), { 112, 48 })
		-- the tree window is gone before the scheduled resize
		kl.before_open({ position = "left" })
		vim.cmd("topleft vertical 30 new")
		vim.bo.filetype = "neo-tree"
		local gone = vim.api.nvim_get_current_win()
		kl.after_open({ position = "left", winid = gone })
		vim.api.nvim_win_close(gone, true)
		vim.wait(20)
		T.eq(#widths(), 2) -- (Vim's own sizing applies; nothing of ours runs, nothing fails)
		-- the tree window was itself split: it isn't directly in a row any more, nothing is restored
		tree = open_tree(kl)
		vim.api.nvim_set_current_win(tree)
		vim.cmd("split")
		local before = widths()
		close_tree(kl, tree)
		T.eq(#widths(), #before - 1)
	end)

	it("does nothing when the screen has no free columns, or the tab page is gone", function()
		local kl = fresh()
		seventy_thirty()
		-- every column is fixed: nothing to scale
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			vim.wo[w].winfixwidth = true
		end
		local tree = open_tree(kl)
		close_tree(kl, tree)
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			vim.wo[w].winfixwidth = false
		end
		-- restore on a tab page that was closed meanwhile
		vim.cmd("tabnew")
		local tab = vim.api.nvim_get_current_tabpage()
		tree = open_tree(kl)
		kl.before_close({ position = "left" })
		vim.cmd("tabclose")
		kl.restore(tab)
		T.eq(#vim.api.nvim_list_tabpages(), 1)
	end)

	it("resizes with the function of this Neovim version", function()
		local kl = fresh()
		seventy_thirty()
		local used = {}
		T.stub(vim.fn, "has", function(f)
			return f == "nvim-0.13" and 0 or 1
		end)
		local set_width = vim.api.nvim_win_set_width
		T.stub(vim.api, "nvim_win_set_width", function(win, width)
			used.old = true
			return set_width(win, width)
		end)
		local tree = open_tree(kl)
		close_tree(kl, tree)
		T.ok(used.old)
		T.eq(widths(), { 112, 48 })
	end)

	it("scales around fixed-width windows and split columns when the layout changed while the tree was open", function()
		local kl = fresh()
		seventy_thirty()
		vim.cmd("wincmd l | split | wincmd h") -- the right side: two windows on top of each other
		vim.cmd("botright vertical 20 new")
		vim.wo.winfixwidth = true
		local fixed = vim.api.nvim_get_current_win()
		vim.cmd("wincmd t")
		local left = vim.api.nvim_get_current_win()
		local tree = open_tree(kl)
		vim.api.nvim_win_set_width(left, 60) -- changed while the tree is open
		close_tree(kl, tree)
		T.eq(vim.api.nvim_win_get_width(fixed), 20)
		-- every column is used: left + right side + fixed + separators = the screen
		local right = vim.fn.win_getid(vim.fn.winnr("l"))
		vim.api.nvim_set_current_win(left)
		right = vim.fn.win_getid(vim.fn.winnr("l"))
		T.eq(vim.api.nvim_win_get_width(left) + vim.api.nvim_win_get_width(right) + 20 + 2, vim.o.columns)
		T.ok(vim.api.nvim_win_get_width(left) > vim.api.nvim_win_get_width(right), "the left side stays the wider one")
	end)

	it("never resizes a second neo-tree window", function()
		local kl = fresh()
		seventy_thirty()
		vim.cmd("botright vertical 25 new")
		vim.bo.filetype = "neo-tree" -- e.g. a neo-tree float turned split, or a second tree
		local other_tree = vim.api.nvim_get_current_win()
		vim.cmd("wincmd t")
		local tree = open_tree(kl)
		T.eq(vim.api.nvim_win_get_width(other_tree), 25)
		close_tree(kl, tree)
		T.eq(vim.api.nvim_win_get_width(other_tree), 25)
	end)

	it("drops a pending resize when the tree's state was cleared meanwhile", function()
		local kl = fresh()
		seventy_thirty()
		kl.before_open({ position = "left" })
		vim.cmd("topleft vertical 30 new")
		vim.bo.filetype = "neo-tree"
		local tree = vim.api.nvim_get_current_win()
		local before = widths()
		kl.after_open({ position = "left", winid = tree })
		kl.restore(vim.api.nvim_get_current_tabpage()) -- state cleared before the scheduled resize runs
		vim.wait(20)
		T.eq(widths(), before)
		-- an "after open" for a tree that isn't a sidebar is ignored too
		kl.before_open({ position = "left" })
		kl.after_open({ position = "top", winid = tree })
		vim.wait(20)
		T.eq(widths(), before)
	end)

	it("hands its handlers to neo-tree", function()
		local kl = fresh()
		T.eq(
			vim.tbl_map(function(h)
				return h.event
			end, kl.event_handlers),
			{
				"neo_tree_window_before_open",
				"neo_tree_window_after_open",
				"neo_tree_window_before_close",
				"neo_tree_window_after_close",
			}
		)
		T.eq(kl.event_handlers[1].handler, kl.before_open)
		T.eq(kl.event_handlers[4].handler, kl.after_close)
	end)
end)
