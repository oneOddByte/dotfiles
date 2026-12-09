return {
	{
		"nvim-treesitter/nvim-treesitter",
		lazy = false,
		branch = "main",
		build = ":TSUpdate",
		dependencies = {
			"windwp/nvim-ts-autotag",
			"nvim-treesitter/nvim-treesitter-textobjects",
		},
		init = function()
			-- Map filetypes to tree-sitter parsers
			vim.treesitter.language.register("cpp", { "arduino", "ino" })

			-- Enable highlighting + indentation for every filetype
			vim.api.nvim_create_autocmd("FileType", {
				callback = function(ev)
					-- Skip Tree-sitter entirely for large files: the CST alone
					-- can use 20× the file size in RAM and will OOM on 1+ GB files.
					if vim.b[ev.buf].large_file then
						return
					end
					pcall(vim.treesitter.start)
					vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
				end,
			})

			-- Install parsers if missing (replaces ensure_installed)
			local wanted = {
				"json",
				"html",
				"css",
				"bash",
				"lua",
				"vim",
				"gitignore",
				"vimdoc",
				"c",
				"cpp",
				"java",
				"yaml",
				"markdown",
				"markdown_inline",
				"python",
			}
			local installed = require("nvim-treesitter.config").get_installed()
			local to_install = vim.iter(wanted)
				:filter(function(p)
					return not vim.tbl_contains(installed, p)
				end)
				:totable()
			if #to_install > 0 then
				require("nvim-treesitter").install(to_install)
			end
		end,

		config = function()
			-- nvim-ts-autotag is now configured standalone
			require("nvim-ts-autotag").setup()

			-- Incremental selection via Neovim built-in Tree-sitter API
			vim.keymap.set({ "n", "x" }, "<C-space>", function()
				vim.treesitter.select("parent")
			end, { desc = "Init or expand treesitter selection" })

			vim.keymap.set("x", "<bs>", function()
				vim.treesitter.select("child")
			end, { desc = "Shrink treesitter selection" })
		end,
	},
	{
		"nvim-treesitter/nvim-treesitter-context",
		event = "VeryLazy",
		config = function()
			require("treesitter-context").setup({
				enable = true,
				max_lines = 1,
				mode = "cursor",
			})
		end,
	},
}
