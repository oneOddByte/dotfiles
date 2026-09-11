local M = {}

local extractor_script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h") .. "/doc_extractor.py"

-- Standard Zeal docset locations
local docset_dirs = {
    vim.fn.expand("~/.local/share/Zeal/Zeal/docsets"),
    vim.fn.expand("~/.var/app/org.zealdocs.Zeal/data/Zeal/Zeal/docsets"),
    vim.fn.expand("~/Library/Application Support/Zeal/Zeal/docsets"),
}

-- Map filetypes to docset name keywords
local ft_docset_map = {
    cuda = { "CUDA", "CUDA_Contrib", "CUDA_C_Cheatsheet", "C++", "C" },
    cu = { "CUDA", "CUDA_Contrib", "CUDA_C_Cheatsheet", "C++", "C" },
    cuh = { "CUDA", "CUDA_Contrib", "CUDA_C_Cheatsheet", "C++", "C" },
    cpp = { "C++", "C", "CUDA", "CUDA_Contrib" },
    cc = { "C++", "C", "CUDA", "CUDA_Contrib" },
    cxx = { "C++", "C", "CUDA", "CUDA_Contrib" },
    c = { "C", "C++" },
    h = { "C", "C++", "CUDA" },
    hpp = { "C++", "C" },
    python = { "Python_3", "Python 3", "Python", "NumPy", "PyTorch", "Pandas", "SciPy" },
    lua = { "Lua_5.4", "Lua 5.3", "Lua", "Neovim" },
    rust = { "Rust" },
    go = { "Go" },
    javascript = { "JavaScript", "NodeJS", "React" },
    typescript = { "TypeScript", "JavaScript", "React", "NodeJS" },
    javascriptreact = { "React", "JavaScript" },
    typescriptreact = { "React", "TypeScript", "JavaScript" },
    sh = { "Bash" },
    bash = { "Bash" },
    zsh = { "Bash" },
    java = { "Java", "Java_SE8", "Java_SE11", "Java_SE17", "Java_SE21" },
}

local float_state = { win = nil, buf = nil }

-- Discover all installed Zeal docsets
function M.get_installed_docsets()
    local docsets = {}
    local seen = {}
    for _, dir in ipairs(docset_dirs) do
        if vim.fn.isdirectory(dir) == 1 then
            local entries = vim.fn.readdir(dir)
            for _, item in ipairs(entries) do
                if item:match("%.docset$") and not seen[item] then
                    seen[item] = true
                    local name = item:gsub("%.docset$", "")
                    local docset_path = dir .. "/" .. item
                    local db_path = docset_path .. "/Contents/Resources/docSet.dsidx"
                    if vim.fn.filereadable(db_path) == 1 then
                        table.insert(docsets, {
                            name = name,
                            path = docset_path,
                            db_path = db_path,
                        })
                    end
                end
            end
        end
    end
    return docsets
end

-- Get symbol under cursor or visual selection
function M.get_selected_or_cursor_word()
    local mode = vim.fn.mode()
    if mode == "v" or mode == "V" or mode == "\22" then
        local saved_reg = vim.fn.getreg("v")
        local saved_type = vim.fn.getregtype("v")
        vim.cmd('normal! "vy')
        local selection = vim.fn.getreg("v")
        vim.fn.setreg("v", saved_reg, saved_type)
        return vim.trim(selection)
    else
        return vim.fn.expand("<cword>")
    end
end

-- Query SQLite index inside docsets for a symbol
function M.find_in_docsets(query, docsets)
    if vim.fn.executable("sqlite3") ~= 1 or not query or query == "" then
        return nil
    end

    local sanitized = query:gsub("'", "''")

    for _, ds in ipairs(docsets) do
        -- 1. Exact match
        local sql_exact = string.format("SELECT name, type, path FROM searchIndex WHERE name = '%s' LIMIT 1;", sanitized)
        local out = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, sql_exact })
        if vim.v.shell_error == 0 and #out > 0 and out[1] ~= "" then
            local parts = vim.split(out[1], "|", { plain = true })
            return {
                docset = ds.name,
                docset_path = ds.path,
                name = parts[1] or query,
                type = parts[2] or "",
                path = parts[3] or "",
                exact = true,
            }
        end

        -- 2. Case-insensitive exact match
        local sql_nocase = string.format("SELECT name, type, path FROM searchIndex WHERE name = '%s' COLLATE NOCASE LIMIT 1;", sanitized)
        local out_nocase = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, sql_nocase })
        if vim.v.shell_error == 0 and #out_nocase > 0 and out_nocase[1] ~= "" then
            local parts = vim.split(out_nocase[1], "|", { plain = true })
            return {
                docset = ds.name,
                docset_path = ds.path,
                name = parts[1] or query,
                type = parts[2] or "",
                path = parts[3] or "",
                exact = true,
            }
        end

        -- 3. Prefix match
        local sql_like = string.format("SELECT name, type, path FROM searchIndex WHERE name LIKE '%s%%' LIMIT 1;", sanitized)
        local out_like = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, sql_like })
        if vim.v.shell_error == 0 and #out_like > 0 and out_like[1] ~= "" then
            local parts = vim.split(out_like[1], "|", { plain = true })
            return {
                docset = ds.name,
                docset_path = ds.path,
                name = parts[1] or query,
                type = parts[2] or "",
                path = parts[3] or "",
                exact = false,
            }
        end
    end

    return nil
end

-- Extract markdown documentation from docset HTML using python extractor
function M.extract_markdown(docset_path, rel_path)
    if vim.fn.executable("python3") ~= 1 or vim.fn.filereadable(extractor_script) ~= 1 then
        return nil
    end

    local lines = vim.fn.systemlist({ "python3", extractor_script, docset_path, rel_path })
    if vim.v.shell_error == 0 and #lines > 0 then
        return table.concat(lines, "\n")
    end
    return nil
end

-- Display documentation in a floating window inside Neovim
function M.show_doc_float(content, title)
    -- Close existing float if open
    if float_state.win and vim.api.nvim_win_is_valid(float_state.win) then
        pcall(vim.api.nvim_win_close, float_state.win, true)
    end

    local lines
    if type(content) == "table" then
        lines = content
    else
        lines = vim.split(content or "No documentation found", "\n", { plain = true })
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].filetype = "markdown"
    vim.bo[buf].swapfile = false

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false

    local width = math.min(100, math.floor(vim.o.columns * 0.85))
    local height = math.min(32, math.max(12, math.floor(vim.o.lines * 0.75)))
    local row = math.floor((vim.o.lines - height) / 2)
    local col = math.floor((vim.o.columns - width) / 2)

    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = row,
        col = col,
        style = "minimal",
        border = "rounded",
        title = " " .. (title or "Documentation") .. " ",
        title_pos = "center",
        focusable = true,
    })

    vim.wo[win].wrap = true
    vim.wo[win].linebreak = true
    vim.wo[win].cursorline = true
    vim.wo[win].conceallevel = 2

    float_state = { win = win, buf = buf }

    -- Keymaps for floating window
    local bopts = { buffer = buf, noremap = true, silent = true }
    vim.keymap.set("n", "q", function()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end, bopts)
    vim.keymap.set("n", "<Esc>", function()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end, bopts)
    vim.keymap.set("n", "J", "5j", bopts)
    vim.keymap.set("n", "K", "5k", bopts)
    vim.keymap.set("n", "<C-d>", "<C-d>", bopts)
    vim.keymap.set("n", "<C-u>", "<C-u>", bopts)
end

-- Open manual in a floating terminal inside Neovim
function M.open_terminal_doc(cmd_str, title)
    local width = math.min(100, math.floor(vim.o.columns * 0.85))
    local height = math.min(32, math.max(12, math.floor(vim.o.lines * 0.75)))
    local row = math.floor((vim.o.lines - height) / 2)
    local col = math.floor((vim.o.columns - width) / 2)

    local buf = vim.api.nvim_create_buf(false, true)
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = row,
        col = col,
        style = "minimal",
        border = "rounded",
        title = " " .. (title or "Manual") .. " ",
        title_pos = "center",
        focusable = true,
    })

    vim.fn.termopen(cmd_str)
    vim.cmd("startinsert")

    local bopts = { buffer = buf, noremap = true, silent = true }
    vim.keymap.set("n", "q", function()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end, bopts)
    vim.keymap.set("t", "<Esc><Esc>", function()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end, bopts)
end

-- Check if cppman or man knows the symbol
function M.try_man_or_cppman(query, ft)
    ft = ft or vim.bo.filetype

    -- Try cppman for C/C++/CUDA
    if (ft == "cpp" or ft == "c" or ft == "cuda" or ft == "cu" or ft == "cuh") and vim.fn.executable("cppman") == 1 then
        local out = vim.fn.systemlist({ "cppman", "-f", query })
        if vim.v.shell_error == 0 and #out > 0 and not out[1]:match("error:") and not out[1]:match("No manual entry") then
            M.open_terminal_doc("cppman " .. query, "cppman: " .. query)
            return true
        end
    end

    -- Try man (sections 3, 2, 1)
    if vim.fn.executable("man") == 1 then
        local man_path = vim.fn.systemlist({ "man", "-w", query })
        if vim.v.shell_error == 0 and #man_path > 0 and vim.fn.filereadable(man_path[1]) == 1 then
            M.open_terminal_doc("man " .. query, "man: " .. query)
            return true
        end
    end

    return false
end

-- Web fallback
function M.open_web(query, ft)
    ft = ft or vim.bo.filetype
    local url
    local encoded = vim.fn.escape(query, "&?=#")

    if ft == "cuda" or ft == "cu" or ft == "cuh" then
        url = "https://docs.nvidia.com/search/?q=" .. encoded
    elseif ft == "cpp" or ft == "c" or ft == "hpp" or ft == "h" then
        url = "https://en.cppreference.com/mwiki/index.php?search=" .. encoded
    elseif ft == "python" then
        url = "https://docs.python.org/3/search.html?q=" .. encoded
    else
        url = "https://devdocs.io/#q=" .. encoded
    end

    if vim.fn.executable("xdg-open") == 1 then
        vim.fn.jobstart({ "xdg-open", url }, { detach = true })
        vim.notify("🌐 Web doc fallback: " .. url, vim.log.levels.INFO)
    else
        vim.notify("Documentation URL: " .. url, vim.log.levels.INFO)
    end
end

-- Smart Fallback Pipeline (all inside Neovim!)
function M.smart_lookup(query)
    query = (query and query ~= "") and query or M.get_selected_or_cursor_word()
    if not query or query == "" then
        vim.notify("No symbol under cursor or selected", vim.log.levels.WARN)
        return
    end

    local ft = vim.bo.filetype
    local installed = M.get_installed_docsets()

    -- Filter docsets relevant to current filetype
    local target_keys = ft_docset_map[ft] or {}
    local relevant_docsets = {}
    local other_docsets = {}

    for _, ds in ipairs(installed) do
        local matched = false
        for _, k in ipairs(target_keys) do
            if ds.name:lower():find(k:lower(), 1, true) then
                table.insert(relevant_docsets, ds)
                matched = true
                break
            end
        end
        if not matched then
            table.insert(other_docsets, ds)
        end
    end

    -- Priority 1: Check Zeal Docsets & render directly in Neovim floating preview
    local result = M.find_in_docsets(query, relevant_docsets)
    if not result and #other_docsets > 0 then
        result = M.find_in_docsets(query, other_docsets)
    end

    if result then
        local md = M.extract_markdown(result.docset_path, result.path)
        if md and md ~= "" then
            local title = string.format("📖 %s: %s [%s]", result.docset, result.name, result.type)
            M.show_doc_float(md, title)
            return
        end
    end

    -- Priority 2: Fallback to LSP Hover inside Neovim
    local clients = {}
    if vim.lsp.get_clients then
        clients = vim.lsp.get_clients({ bufnr = 0 })
    elseif vim.lsp.get_active_clients then
        clients = vim.lsp.get_active_clients({ bufnr = 0 })
    end

    if #clients > 0 then
        vim.lsp.buf.hover()
        return
    end

    -- Priority 3: Fallback to cppman / man inside Neovim floating terminal
    if M.try_man_or_cppman(query, ft) then
        return
    end

    -- Priority 4: Web fallback
    M.open_web(query, ft)
end

-- Telescope Zeal Picker with live Markdown preview
function M.telescope_zeal(opts)
    opts = opts or {}
    local pickers = require("telescope.pickers")
    local finders = require("telescope.finders")
    local conf = require("telescope.config").values
    local actions = require("telescope.actions")
    local action_state = require("telescope.actions.state")
    local entry_display = require("telescope.pickers.entry_display")
    local previewers = require("telescope.previewers")

    local docsets = M.get_installed_docsets()
    if #docsets == 0 then
        vim.notify("No Zeal docsets found in ~/.local/share/Zeal/Zeal/docsets", vim.log.levels.WARN)
        return
    end

    local items = {}
    for _, ds in ipairs(docsets) do
        local query_sql = "SELECT name, type, path FROM searchIndex ORDER BY name ASC;"
        local lines = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, query_sql })
        if vim.v.shell_error == 0 then
            for _, line in ipairs(lines) do
                local parts = vim.split(line, "|", { plain = true })
                if #parts >= 3 then
                    table.insert(items, {
                        name = parts[1],
                        type = parts[2],
                        path = parts[3],
                        docset = ds.name,
                        docset_path = ds.path,
                    })
                end
            end
        end
    end

    if #items == 0 then
        vim.notify("No symbols indexed in installed docsets", vim.log.levels.WARN)
        return
    end

    local displayer = entry_display.create({
        separator = " ",
        items = {
            { width = 22 },
            { width = 12 },
            { remaining = true },
        },
    })

    local make_display = function(entry)
        return displayer({
            { entry.value.docset, "TelescopeResultsIdentifier" },
            { "[" .. entry.value.type .. "]", "TelescopeResultsComment" },
            entry.value.name,
        })
    end

    local doc_previewer = previewers.new_buffer_previewer({
        title = "Documentation Preview",
        define_preview = function(self, entry, status)
            local md = M.extract_markdown(entry.value.docset_path, entry.value.path)
            local lines = vim.split(md or "No preview available", "\n", { plain = true })
            vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, false, lines)
            vim.bo[self.state.bufnr].filetype = "markdown"
            vim.wo[self.state.winid].wrap = true
            vim.wo[self.state.winid].linebreak = true
            vim.wo[self.state.winid].conceallevel = 2
        end,
    })

    pickers.new(opts, {
        prompt_title = string.format("Zeal Docsets (%d symbols)", #items),
        finder = finders.new_table({
            results = items,
            entry_maker = function(item)
                return {
                    value = item,
                    display = make_display,
                    ordinal = string.format("%s %s %s", item.name, item.type, item.docset),
                }
            end,
        }),
        previewer = doc_previewer,
        sorter = conf.generic_sorter(opts),
        attach_mappings = function(prompt_bufnr, map)
            actions.select_default:replace(function()
                actions.close(prompt_bufnr)
                local selection = action_state.get_selected_entry()
                if selection and selection.value then
                    local md = M.extract_markdown(selection.value.docset_path, selection.value.path)
                    local title = string.format("📖 %s: %s [%s]", selection.value.docset, selection.value.name, selection.value.type)
                    M.show_doc_float(md, title)
                end
            end)
            return true
        end,
    }):find()
end

-- User commands
vim.api.nvim_create_user_command("Doc", function(opts)
    local query = opts.args
    if query and query ~= "" then
        M.smart_lookup(query)
    else
        M.smart_lookup()
    end
end, { nargs = "?", desc = "Smart documentation lookup (inside Neovim float)" })

vim.api.nvim_create_user_command("DocWeb", function(opts)
    local query = (opts.args and opts.args ~= "") and opts.args or M.get_selected_or_cursor_word()
    M.open_web(query)
end, { nargs = "?", desc = "Search online documentation" })

vim.api.nvim_create_user_command("DocTelescope", function()
    M.telescope_zeal()
end, { desc = "Fuzzy find docset symbols with live Markdown preview in Telescope" })

return M
