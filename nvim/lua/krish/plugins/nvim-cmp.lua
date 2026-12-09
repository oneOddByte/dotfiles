return {
	"hrsh7th/nvim-cmp",

	event = "InsertEnter",
	-- event = { "InsertEnter", "BufReadPre", "BufNewFile" },

	dependencies = {
		"hrsh7th/cmp-path", -- source for file system paths
		"hrsh7th/cmp-buffer", -- source for text in buffer
		"hrsh7th/cmp-nvim-lsp", -- dependency for LSP source

		{
			"L3MON4D3/LuaSnip",
			-- follow latest release.
			version = "v2.*", -- Replace <CurrentMajor> by the latest released major (first number of latest release)
			-- install jsregexp (optional!).
			build = "make install_jsregexp",
			lazy = true,
			event = "InsertEnter",
		},

		{
			"rafamadriz/friendly-snippets",
			lazy = true, -- CRUCIAL
			event = "InsertEnter",
		},

		"saadparwaiz1/cmp_luasnip", -- for autocompletion
		"onsails/lspkind.nvim", -- vs-code like pictograms
	},

	config = function()
		-- Neovim 0.12 compatibility: sanitize LSP responses (vim.NIL / non-tables)
		local ok_cmp_lsp, cmp_lsp_source = pcall(require, "cmp_nvim_lsp.source")
		if ok_cmp_lsp and cmp_lsp_source and cmp_lsp_source.complete then
			local orig_complete = cmp_lsp_source.complete
			cmp_lsp_source.complete = function(self, params, callback)
				orig_complete(self, params, function(response)
					if type(response) ~= "table" then
						response = {}
					end
					if type(response.items) ~= "table" then
						response.items = nil
					end
					callback(response)
				end)
			end
		end

		local cmp = require("cmp")

		local luasnip = require("luasnip")
		local s = luasnip.snippet
		local t = luasnip.text_node

		luasnip.add_snippets("html", {
			s("frameset", {
				t({
					'  <frameset rows="*,*">',
					'    <frame src="top.html">',
					'    <frame src="bottom.html">',
					"  </frameset>",
				}),
			}),
		})

		local lspkind = require("lspkind")

		-- loads vscode style snippets from installed plugins (e.g. friendly-snippets)
		require("luasnip.loaders.from_vscode").lazy_load()

		-- Create capabilities for LSP
		local capabilities = vim.lsp.protocol.make_client_capabilities()
		-- capabilities = require("cmp_nvim_lsp").default_capabilities(capabilities)

		-- Make capabilities available globally for LSP configurations
		-- This will be used by your lspconfig setup
		_G.capabilities = capabilities

		--
		--

		-- Set up keymapping for jumping between snippet fields (but not affecting Tab completion)
		vim.keymap.set({ "i", "s" }, "<C-j>", function()
			if luasnip.jumpable(1) then
				luasnip.jump(1)
			end
		end, { silent = true })

		-- Jump backwards
		vim.keymap.set({ "i", "s" }, "<C-k>", function()
			if luasnip.jumpable(-1) then
				luasnip.jump(-1)
			end
		end, { silent = true })

		--
		--

		cmp.setup({
			completion = {
				completeopt = "menu,menuone,preview,noselect",
			},
			snippet = { -- configure how nvim-cmp interacts with snippet engine
				expand = function(args)
					luasnip.lsp_expand(args.body)
				end,
			},
			mapping = cmp.mapping.preset.insert({
				["<C-k>"] = cmp.mapping.select_prev_item(), -- previous suggestion
				["<C-j>"] = cmp.mapping.select_next_item(), -- next suggestion
				["<M-k>"] = cmp.mapping.select_prev_item(), -- previous suggestion
				["<M-j>"] = cmp.mapping.select_next_item(), -- next suggestion
				["<C-b>"] = cmp.mapping.scroll_docs(-4),
				["<C-f>"] = cmp.mapping.scroll_docs(4),
				["<C-Space>"] = cmp.mapping.complete(), -- show completion suggestions
				["<C-e>"] = cmp.mapping.abort(), -- close completion window
				["<CR>"] = cmp.mapping.confirm({ select = false }), -- confirm selection with Enter
				["<Tab>"] = cmp.mapping.confirm({ select = false }), -- confirm selection with Tab
			}),
			-- sources for autocompletion
			sources = cmp.config.sources(vim.tbl_filter(function(s)
				return s ~= nil
			end, {
				{ name = "nvim_lsp" },
				{ name = "luasnip" }, -- snippets
				-- Skip buffer indexing on large files: 40M+ lines would fill LuaJIT heap.
				not vim.b.large_file and { name = "buffer" } or nil,
				{ name = "path" }, -- file system paths
			})),

			exclude = { "java " },

			-- configure lspkind for vs-code like pictograms in completion menu
			formatting = {
				format = lspkind.cmp_format({
					mode = "text",
					maxwidth = 70,
					ellipsis_char = "...",
				}),
			},
		}) -- sources for autocompletion
	end,
}
-- return {
-- 	"hrsh7th/nvim-cmp",
-- 	event = "InsertEnter",
-- 	dependencies = {
-- 		"hrsh7th/cmp-buffer", -- source for text in buffer
-- 		"hrsh7th/cmp-path", -- source for file system paths
-- 		{
-- 			"L3MON4D3/LuaSnip",
-- 			-- follow latest release.
-- 			version = "v2.*", -- Replace <CurrentMajor> by the latest released major (first number of latest release)
-- 			-- install jsregexp (optional!).
-- 			build = "make install_jsregexp",
-- 		},
-- 		"saadparwaiz1/cmp_luasnip", -- for autocompletion
-- 		"rafamadriz/friendly-snippets", -- useful snippets
-- 		"onsails/lspkind.nvim", -- vs-code like pictograms
-- 	},
-- 	config = function()
-- 		local cmp = require("cmp")
--
-- 		local luasnip = require("luasnip")
--
-- 		local lspkind = require("lspkind")
--
-- 		-- loads vscode style snippets from installed plugins (e.g. friendly-snippets)
-- 		require("luasnip.loaders.from_vscode").lazy_load()
--
-- 		cmp.setup({
-- 			completion = {
-- 				completeopt = "menu,menuone,preview,noselect",
-- 			},
-- 			snippet = { -- configure how nvim-cmp interacts with snippet engine
-- 				expand = function(args)
-- 					luasnip.lsp_expand(args.body)
-- 				end,
-- 			},
-- 			mapping = cmp.mapping.preset.insert({
-- 				["<C-k>"] = cmp.mapping.select_prev_item(), -- previous suggestion
-- 				["<C-j>"] = cmp.mapping.select_next_item(), -- next suggestion
-- 				["<C-b>"] = cmp.mapping.scroll_docs(-4),
-- 				["<C-f>"] = cmp.mapping.scroll_docs(4),
-- 				["<C-Space>"] = cmp.mapping.complete(), -- show completion suggestions
-- 				["<C-e>"] = cmp.mapping.abort(), -- close completion window
-- 				["<CR>"] = cmp.mapping.confirm({ select = false }),
-- 			}),
-- 			-- sources for autocompletion
-- 			sources = cmp.config.sources({
-- 				{ name = "nvim_lsp" },
-- 				{ name = "luasnip" }, -- snippets
-- 				{ name = "buffer" }, -- text within current buffer
-- 				{ name = "path" }, -- file system paths
-- 			}),
--
-- 			-- configure lspkind for vs-code like pictograms in completion menu
-- 			formatting = {
-- 				format = lspkind.cmp_format({
-- 					maxwidth = 50,
-- 					ellipsis_char = "...",
-- 				}),
-- 			},
-- 		})
-- 	end,
-- }
