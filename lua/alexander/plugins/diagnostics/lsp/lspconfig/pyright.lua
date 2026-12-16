-- Python language server. Added 2026-12-15: pyright looks for installed packages in the `python` on the search path
-- only, so a project's own virtual environment was ignored (every import from it "could not be resolved") unless it was
-- activated before Neovim started. Now the project's `.venv` (uv, poetry) or `venv` is used by itself.
local M = {}

---The Python of the virtual environment in `dir` or the nearest folder above it (a uv workspace has one `.venv` at its
---top), not looking in the home folder or above; nil when there is none.
---@param dir string
---@return string|nil
local function venv_python(dir)
	local home = vim.fs.normalize(vim.uv.os_homedir() or "")
	local folders = { vim.fs.normalize(dir) }
	vim.list_extend(folders, vim.iter(vim.fs.parents(folders[1])):totable())
	for _, folder in ipairs(folders) do
		if folder == home then
			return nil
		end
		for _, name in ipairs({ ".venv", "venv" }) do
			for _, program in ipairs({ "bin/python", "Scripts/python.exe" }) do -- (Scripts: Windows)
				local python = vim.fs.joinpath(folder, name, program)
				if vim.uv.fs_stat(python) then
					return python
				end
			end
		end
	end
end

-- Runs before each project's server starts, with that project's own copy of the settings. Left alone: an activated
-- environment (its python is first on the search path) and a pythonPath that is already set. `:LspPyrightSetPythonPath
-- <path>` still changes it, and `venvPath` + `venv` in a pyrightconfig.json still win.
M.before_init = function(_, config)
	if vim.env.VIRTUAL_ENV or vim.env.CONDA_PREFIX then
		return
	end
	local python = config.settings.python
	python.pythonPath = python.pythonPath or venv_python(config.root_dir or vim.fn.getcwd())
end

return M
