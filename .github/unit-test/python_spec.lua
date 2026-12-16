-- Python: the language server uses the project's own virtual environment (diagnostics/lsp/lspconfig/pyright.lua). That
-- pyright then really finds the packages is checked by the whole-config test; here only this config's own logic.
local SERVER = "alexander.plugins.diagnostics.lsp.lspconfig.pyright"

describe("Python", function()
	-- The Python chosen for a project in `root` (nil = the one on the search path).
	local function chosen(root, pythonPath)
		local config = { root_dir = root, settings = { python = { pythonPath = pythonPath, analysis = {} } } }
		require(SERVER).before_init({}, config)
		T.eq(config.settings.python.analysis, {}, "the other settings stay")
		return config.settings.python.pythonPath
	end

	local function folder()
		T.env("VIRTUAL_ENV", nil)
		T.env("CONDA_PREFIX", nil)
		return vim.fs.normalize(T.tmpdir())
	end

	it("uses the project's virtual environment, on every system", function()
		for _, path in ipairs({ ".venv/bin/python", "venv/bin/python", ".venv/Scripts/python.exe" }) do
			local root = folder() .. "/" .. path:gsub("%W", "_")
			vim.fn.mkdir(root, "p")
			T.eq(chosen(root), nil, "no environment")
			T.write(root .. "/" .. path, "")
			T.eq(chosen(root), root .. "/" .. path)
		end
	end)

	it("takes the nearest environment above the project, .venv before venv", function()
		local top = folder()
		local project = top .. "/packages/app"
		vim.fn.mkdir(project, "p")
		T.write(top .. "/.venv/bin/python", "")
		T.eq(chosen(project), top .. "/.venv/bin/python")
		T.write(project .. "/venv/bin/python", "")
		T.eq(chosen(project), project .. "/venv/bin/python")
		T.write(project .. "/.venv/bin/python", "")
		T.eq(chosen(project), project .. "/.venv/bin/python")
	end)

	it("doesn't take an environment from the home folder or above", function()
		local top = folder()
		local home = top .. "/home"
		vim.fn.mkdir(home .. "/project", "p")
		T.stub(vim.uv, "os_homedir", function()
			return home
		end)
		T.write(home .. "/.venv/bin/python", "")
		T.write(top .. "/.venv/bin/python", "")
		T.eq(chosen(home .. "/project"), nil)
	end)

	it("looks in the working folder for a file outside any project", function()
		local dir = folder()
		T.write(dir .. "/.venv/bin/python", "")
		T.stub(vim.fn, "getcwd", function()
			return dir
		end)
		T.eq(chosen(nil), dir .. "/.venv/bin/python")
	end)

	it("leaves an activated environment and a Python that is already set alone", function()
		local root = folder()
		T.write(root .. "/.venv/bin/python", "")
		T.eq(chosen(root, "/my/python"), "/my/python")
		T.env("VIRTUAL_ENV", "/active")
		T.eq(chosen(root), nil)
		T.env("VIRTUAL_ENV", nil)
		T.env("CONDA_PREFIX", "/conda")
		T.eq(chosen(root), nil)
	end)
end)
