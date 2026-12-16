local M = {}

M.keys = {
	{ "<leader>Rs", desc = "Send request" },
	{ "<leader>Ra", desc = "Send all requests" },
	{ "<leader>Rb", desc = "Open scratchpad" },
}

M.ft = {
	"http",
	"rest",
}

M.opts = {
	-- Kulala's defaults, except send keys use Visual-only ("x") instead of "v" (Visual + Select),
	-- so they don't fire while typing into a snippet placeholder.
	global_keymaps = {
		["Send request"] = {
			"<leader>Rs",
			function()
				require("kulala").run()
			end,
			mode = { "n", "x" },
		},
		["Send request <cr>"] = {
			"<CR>",
			function()
				require("kulala").run()
			end,
			mode = { "n", "x" },
			ft = { "http", "rest" },
		},
		["Send all requests"] = {
			"<leader>Ra",
			function()
				require("kulala").run_all()
			end,
			mode = { "n", "x" },
		},
	},
	global_keymaps_prefix = "<leader>R",
	kulala_keymaps_prefix = "",
}

-- Kulala publishes its core program for Windows only as an x86_64 build (Dec 2026: no windows-aarch64). Windows on
-- ARM runs x86_64 programs through its built-in emulation, so download that build there. Kulala's checksum check
-- still applies (the x86_64 file is in its checksum list). Steps aside once Kulala lists a native build.
function M.use_x64_core_on_windows_arm()
	local os_name, arch = require("alexander.tools.platform").platform()
	if os_name ~= "win" or arch ~= "arm64" then
		return false
	end
	local backend = require("kulala.backend")
	local checksums = require("kulala.globals.versions.backend_checksums")
	local native = backend.get_release_bin_name
	---@diagnostic disable-next-line: duplicate-set-field -- replacing Kulala's function on purpose
	backend.get_release_bin_name = function()
		local name = native()
		if checksums[name] then
			return name -- a native build exists
		end
		return (name:gsub("%-windows%-[%w_]+", "-windows-x86_64")) -- keeps the ".exe"
	end
	return true
end

-- Kulala's core (curl + OpenSSL) has no list of trusted certificates on Windows ("no trust anchors configured"), so
-- every HTTPS request fails (Dec 2026, core 3.2.1). Point it at Git for Windows' certificate bundle (Mozilla's list;
-- Git is required by this config anyway) unless a bundle is already configured. Windows only.
function M.ca_bundle_on_windows()
	if vim.fn.has("win32") == 0 or vim.env.SSL_CERT_FILE or vim.env.CURL_CA_BUNDLE then
		return nil
	end
	local roots = {}
	local git = vim.fn.exepath("git")
	if git ~= "" then
		roots[#roots + 1] = vim.fn.fnamemodify(git, ":h:h") -- …\Git\cmd\git.exe → …\Git
	end
	roots[#roots + 1] = (vim.env.ProgramFiles or "C:\\Program Files") .. "\\Git"
	for _, root in ipairs(roots) do
		for _, rel in ipairs({
			"mingw64/etc/ssl/certs/ca-bundle.crt",
			"clangarm64/etc/ssl/certs/ca-bundle.crt",
			"usr/ssl/certs/ca-bundle.crt",
		}) do
			local bundle = vim.fs.joinpath(root, rel)
			if vim.fn.filereadable(bundle) == 1 then
				vim.env.SSL_CERT_FILE, vim.env.CURL_CA_BUNDLE = bundle, bundle
				return bundle
			end
		end
	end
end

M.config = function(_, opts)
	M.use_x64_core_on_windows_arm()
	M.ca_bundle_on_windows()
	require("kulala").setup(opts)
end

return M
