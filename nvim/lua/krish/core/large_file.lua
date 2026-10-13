-- ==========================
-- LARGE FILE MODE
-- Disables heavy features for files above THRESHOLD bytes.
-- Normal files are completely unaffected.
-- ==========================

local M = {}

-- Files larger than this (in bytes) trigger large file mode.
-- 1 MB is safe: real source files are always < 1 MB.
M.THRESHOLD = 1 * 1024 * 1024 -- 1 MB

-- Called once per buffer to apply all large-file overrides.
local function apply_large_file_mode(bufnr)
	-- Mark the buffer so other plugins can check this flag.
	vim.b[bufnr].large_file = true

	-- ── Folds ────────────────────────────────────────────────────────────
	-- foldmethod=expr runs foldexpr() on every line; catastrophic for 40M+ lines.
	vim.opt_local.foldmethod = "manual"
	vim.opt_local.foldexpr = ""
	vim.opt_local.foldenable = false

	-- ── Undo history ─────────────────────────────────────────────────────
	-- Prevents nvim from serialising a 3 GB buffer to ~/.local/state/nvim/undo/
	vim.opt_local.undofile = false
	vim.opt_local.undolevels = -1

	-- ── Display options ──────────────────────────────────────────────────
	-- wrap=true forces soft-wrap computation on every line at render time.
	-- relativenumber recomputes distances to every visible line on cursor move.
	-- cursorline redraws the entire highlighted row on every cursor move.
	vim.opt_local.wrap = false
	vim.opt_local.relativenumber = false
	vim.opt_local.cursorline = false
	vim.opt_local.number = true -- keep absolute line numbers

	-- ── Syntax / regex highlighting ──────────────────────────────────────
	-- Vim's built-in regex syntax engine is O(n) per render on each line.
	vim.opt_local.syntax = "off"

	-- ── Spell checking ───────────────────────────────────────────────────
	vim.opt_local.spell = false

	-- ── Swap file ────────────────────────────────────────────────────────
	-- Already off globally, but enforce locally too.
	vim.opt_local.swapfile = false

	-- Notify the user once.
	vim.schedule(function()
		vim.notify(
			string.format("Large file mode enabled (> %d MB)", math.floor(M.THRESHOLD / 1024 / 1024)),
			vim.log.levels.INFO,
			{ title = "Large File" }
		)
	end)
end

-- Called after BufRead (plugins have attached) to detach any that ignored the flag.
local function detach_heavy_plugins(bufnr)
	if not vim.b[bufnr].large_file then
		return
	end

	-- ── Tree-sitter ───────────────────────────────────────────────────────
	-- Stop any parser that may have started via the FileType autocmd.
	pcall(vim.treesitter.stop, bufnr)

	-- ── LSP ───────────────────────────────────────────────────────────────
	-- Detach any language servers that attached during VeryLazy.
	local clients = vim.lsp.get_clients({ bufnr = bufnr })
	for _, client in ipairs(clients) do
		vim.lsp.buf_detach_client(bufnr, client.id)
	end

	-- ── indent-blankline ─────────────────────────────────────────────────
	-- ibl walks every visible line for indent guide positions.
	local ok, ibl = pcall(require, "ibl")
	if ok then
		ibl.setup_buffer(bufnr, { enabled = false })
	end
end

-- ── Autocommand wiring ────────────────────────────────────────────────────────

local aug = vim.api.nvim_create_augroup("LargeFileMode", { clear = true })

-- BufReadPre: fires BEFORE the file is read into the buffer.
-- Setting options here ensures foldexpr is never called during load.
vim.api.nvim_create_autocmd("BufReadPre", {
	group = aug,
	callback = function(ev)
		local ok, stat = pcall(vim.uv.fs_stat, ev.match)
		if ok and stat and stat.size > M.THRESHOLD then
			apply_large_file_mode(ev.buf)
		end
	end,
})

-- BufReadPost: fires AFTER the file has been loaded and plugins have attached.
-- Use this to evict anything that slipped through despite the flag.
vim.api.nvim_create_autocmd("BufReadPost", {
	group = aug,
	callback = function(ev)
		detach_heavy_plugins(ev.buf)
	end,
})

return M
