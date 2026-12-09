return {
	"neovim/nvim-lspconfig",

	-- event = { "BufReadPre", "BufNewFile" },
	event = "VeryLazy",

	dependencies = {
		"hrsh7th/cmp-nvim-lsp",
		"folke/neodev.nvim",
		{
			"williamboman/mason.nvim",
			cmd = "Mason",
		},
		{
			"williamboman/mason-lspconfig.nvim",
			lazy = true,
		},
		{
			"WhoIsSethDaniel/mason-tool-installer.nvim",
			lazy = true,
		},
	},
	config = function()
		-- Neovim Lua LSP helper
		require("neodev").setup()

		-- Capabilities for autocompletion (merges cmp-nvim-lsp capabilities into defaults)
		local capabilities = vim.tbl_deep_extend(
			"force",
			vim.lsp.protocol.make_client_capabilities(),
			require("cmp_nvim_lsp").default_capabilities()
		)

		-- Mason setup
		require("mason").setup()

		-- mason-lspconfig: only used for ensure_installed + :LspInstall command
		-- automatic_enable is disabled because we configure servers manually below
		require("mason-lspconfig").setup({
			ensure_installed = {
				"clangd",
				"lua_ls",
				"emmet_ls",
				"pyright",
				"arduino_language_server",
				"gopls",
			},
			automatic_enable = false,
		})

		-- ── Server configurations via vim.lsp.config (nvim 0.11+ API) ──────────

		vim.lsp.config("clangd", {
			capabilities = capabilities,
			cmd = {
				"clangd",
				"--background-index",
				"--clang-tidy",
				"--completion-style=detailed",
				"--header-insertion=iwyu",
			},
			filetypes = { "c", "cpp", "objc", "objcpp" },
			root_markers = { "compile_commands.json", "compile_flags.txt", ".git" },
		})

		vim.lsp.config("pyright", {
			capabilities = capabilities,
			filetypes = { "python" },
			flags = {
				debounce_text_changes = 150,
			},
		})

		vim.lsp.config("ruff", {
			capabilities = capabilities,
			on_init = function(client)
				client.offset_encoding = "utf-16"
			end,
		})

		vim.lsp.config("sqls", {
			capabilities = capabilities,
			on_attach = function(client, bufnr)
				-- 🚫 Disable formatting
				client.server_capabilities.documentFormattingProvider = false
				client.server_capabilities.documentRangeFormattingProvider = false
			end,
			settings = {
				sqls = {
					connections = {}, -- leave empty or configure actual DBs
				},
			},
		})

		vim.lsp.config("lua_ls", {
			capabilities = capabilities,
			on_init = function(client)
				-- Configure lua_ls for Neovim development
				local path = client.workspace_folders
					and client.workspace_folders[1]
					and client.workspace_folders[1].name
				if
					not path
					or path == vim.fn.stdpath("config")
					or not (vim.uv.fs_stat(path .. "/.luarc.json") or vim.uv.fs_stat(path .. "/.luarc.jsonc"))
				then
					client.config.settings = vim.tbl_deep_extend("force", client.config.settings or {}, {
						Lua = {
							runtime = { version = "LuaJIT" },
							workspace = {
								checkThirdParty = false,
								library = { vim.env.VIMRUNTIME },
							},
						},
					})
				end
			end,
			settings = { Lua = {} },
		})

		vim.lsp.config("emmet_ls", {
			capabilities = capabilities,
		})

		vim.lsp.config("gopls", {
			capabilities = capabilities,
			settings = {
				gopls = {
					analyses = {
						unusedparams = true,
					},
					staticcheck = true,
					gofumpt = true,
				},
			},
		})

		local arduino_capabilities = vim.deepcopy(capabilities)
		if arduino_capabilities.workspace then
			arduino_capabilities.workspace.semanticTokens = nil
		end
		if arduino_capabilities.textDocument then
			arduino_capabilities.textDocument.semanticTokens = nil
		end

		vim.lsp.config("arduino_language_server", {
			capabilities = arduino_capabilities,
			cmd = {
				"arduino-language-server",
				"-cli-config",
				vim.fn.expand("~/.arduino15/arduino-cli.yaml"),
				"-cli",
				vim.fn.expand("~/.local/bin/arduino-cli"),
				"-clangd",
				vim.fn.expand("~/.local/share/nvim/mason/bin/clangd"),
				"-fqbn",
				"esp32:esp32:esp32doit-devkit-v1",
			},
			filetypes = { "arduino" },
			root_markers = { "sketch.yaml", "*.ino", ".git" },
			on_init = function(client)
				client.server_capabilities.semanticTokensProvider = nil
				client.server_capabilities.documentFormattingProvider = false
				client.server_capabilities.documentRangeFormattingProvider = false
			end,
		})

		-- ── Enable all configured servers ────────────────────────────────────────
		vim.lsp.enable({
			"clangd",
			"pyright",
			"ruff",
			"sqls",
			"lua_ls",
			"emmet_ls",
			"gopls",
			"arduino_language_server",
		})

		-- ── LspAttach: keymaps set on every LSP buffer attach ───────────────────
		vim.api.nvim_create_autocmd("LspAttach", {
			group = vim.api.nvim_create_augroup("UserLspConfig", { clear = true }),
			callback = function(ev)
				local opts = { buffer = ev.buf, silent = true }

				opts.desc = "Show LSP references"
				vim.keymap.set("n", "gR", "<cmd>Telescope lsp_references<CR>", opts)

				opts.desc = "Go to declaration"
				vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)

				opts.desc = "Show LSP definitions"
				vim.keymap.set("n", "gd", "<cmd>Telescope lsp_definitions<CR>", opts)

				opts.desc = "Show LSP implementations"
				vim.keymap.set("n", "gi", "<cmd>Telescope lsp_implementations<CR>", opts)

				opts.desc = "Show LSP type definitions"
				vim.keymap.set("n", "gt", "<cmd>Telescope lsp_type_definitions<CR>", opts)

				opts.desc = "See available code actions"
				vim.keymap.set({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, opts)

				opts.desc = "Smart rename"
				vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)

				opts.desc = "Show buffer diagnostics"
				vim.keymap.set("n", "<leader>Db", "<cmd>Telescope diagnostics bufnr=0<CR>", opts)

				opts.desc = "Show line diagnostics"
				vim.keymap.set("n", "<leader>Dl", vim.diagnostic.open_float, opts)

				opts.desc = "Go to previous diagnostic"
				vim.keymap.set("n", "[d", vim.diagnostic.goto_prev, opts)

				opts.desc = "Go to next diagnostic"
				vim.keymap.set("n", "]d", vim.diagnostic.goto_next, opts)

				opts.desc = "Show documentation for what is under cursor"
				vim.keymap.set("n", "gh", vim.lsp.buf.hover, opts)

				opts.desc = "Show signature of what is under cursor"
				vim.keymap.set("n", "gK", vim.lsp.buf.signature_help, opts)

				opts.desc = "Restart LSP"
				vim.keymap.set("n", "<leader>rs", ":LspRestart<CR>", opts)
			end,
		})
	end,
}
