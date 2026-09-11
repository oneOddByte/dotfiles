local M = {}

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
        -- 1. Exact match first
        local sql_exact = string.format("SELECT name, type, path FROM searchIndex WHERE name = '%s' LIMIT 1;", sanitized)
        local out = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, sql_exact })
        if vim.v.shell_error == 0 and #out > 0 and out[1] ~= "" then
            local parts = vim.split(out[1], "|", { plain = true })
            return {
                docset = ds.name,
                name = parts[1] or query,
                type = parts[2] or "",
                path = parts[3] or "",
                exact = true,
            }
        end

        -- 2. Prefix match if exact match not found
        local sql_like = string.format("SELECT name, type, path FROM searchIndex WHERE name LIKE '%s%%' LIMIT 1;", sanitized)
        local out_like = vim.fn.systemlist({ "sqlite3", "-list", "-separator", "|", ds.db_path, sql_like })
        if vim.v.shell_error == 0 and #out_like > 0 and out_like[1] ~= "" then
            local parts = vim.split(out_like[1], "|", { plain = true })
            return {
                docset = ds.name,
                name = parts[1] or query,
                type = parts[2] or "",
                path = parts[3] or "",
                exact = false,
            }
        end
    end

    return nil
end

-- Open query in Zeal
function M.open_zeal(query, docset_prefix)
    if vim.fn.executable("zeal") ~= 1 then
        vim.notify("Zeal is not installed or not in PATH", vim.log.levels.WARN)
        return false
    end

    local arg = query
    if docset_prefix and docset_prefix ~= "" then
        arg = string.format("dash-plugin://keys=%s&query=%s", docset_prefix, query)
    end

    vim.fn.jobstart({ "zeal", arg }, { detach = true })
    vim.notify("📖 Zeal docs: " .. (docset_prefix and (docset_prefix .. " → ") or "") .. query, vim.log.levels.INFO)
    return true
end

-- Fallback to man or cppman
function M.try_man_or_cppman(query, ft)
    ft = ft or vim.bo.filetype

    -- Try cppman for C/C++/CUDA
    if (ft == "cpp" or ft == "c" or ft == "cuda" or ft == "cu" or ft == "cuh") and vim.fn.executable("cppman") == 1 then
        local out = vim.fn.systemlist({ "cppman", "-f", query })
        if vim.v.shell_error == 0 and #out > 0 and not out[1]:match("error:") and not out[1]:match("No manual entry") then
            vim.cmd("split")
            vim.cmd("terminal cppman " .. query)
            vim.cmd("startinsert")
            return true
        end
    end

    -- Try man (section 3, 2, 1)
    if vim.fn.executable("man") == 1 then
        local man_path = vim.fn.systemlist({ "man", "-w", query })
        if vim.v.shell_error == 0 and #man_path > 0 and vim.fn.filereadable(man_path[1]) == 1 then
            vim.cmd("split")
            vim.cmd("terminal man " .. query)
            vim.cmd("startinsert")
            return true
        end
    end

    return false
end

-- Fallback to web search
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
        vim.notify("Open in browser: " .. url, vim.log.levels.INFO)
    end
end

-- Smart Fallback Pipeline
function M.smart_lookup(query)
    query = (query and query ~= "") and query or M.get_selected_or_cursor_word()
    if not query or query == "" then
        vim.notify("No symbol under cursor or selected", vim.log.levels.WARN)
        return
    end

    local ft = vim.bo.filetype
    local installed = M.get_installed_docsets()

    -- Identify relevant docsets based on filetype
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

    -- 1. Check Zeal relevant docsets first (e.g. CUDA / C++)
    local result = M.find_in_docsets(query, relevant_docsets)

    -- If not found in relevant docsets, search remaining installed docsets
    if not result and #other_docsets > 0 then
        result = M.find_in_docsets(query, other_docsets)
    end

    if result then
        M.open_zeal(query, result.docset)
        return
    end

    -- Special case for CUDA: if in a cuda file and CUDA docsets are installed,
    -- open Zeal with the CUDA docset prefix anyway (handles fuzzy / guide searches)
    if (ft == "cuda" or ft == "cu" or ft == "cuh") and #relevant_docsets > 0 then
        local prefix = relevant_docsets[1].name
        M.open_zeal(query, prefix)
        return
    end

    -- 2. Fallback to LSP Hover if active
    local clients = {}
    if vim.lsp.get_clients then
        clients = vim.lsp.get_clients({ bufnr = 0 })
    elseif vim.lsp.get_active_clients then
        clients = vim.lsp.get_active_clients({ bufnr = 0 })
    end

    if #clients > 0 then
        vim.notify("Zeal: symbol not found → Fallback: LSP Hover", vim.log.levels.INFO)
        vim.lsp.buf.hover()
        return
    end

    -- 3. Fallback to cppman / man
    if M.try_man_or_cppman(query, ft) then
        vim.notify("Zeal/LSP unavailable → Opened manual for: " .. query, vim.log.levels.INFO)
        return
    end

    -- 4. Fallback to Web Documentation
    M.open_web(query, ft)
end

-- Telescope Picker for Zeal Docsets
function M.telescope_zeal(opts)
    opts = opts or {}
    local pickers = require("telescope.pickers")
    local finders = require("telescope.finders")
    local conf = require("telescope.config").values
    local actions = require("telescope.actions")
    local action_state = require("telescope.actions.state")
    local entry_display = require("telescope.pickers.entry_display")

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
        sorter = conf.generic_sorter(opts),
        attach_mappings = function(prompt_bufnr, map)
            actions.select_default:replace(function()
                actions.close(prompt_bufnr)
                local selection = action_state.get_selected_entry()
                if selection and selection.value then
                    M.open_zeal(selection.value.name, selection.value.docset)
                end
            end)
            return true
        end,
    }):find()
end

-- Setup user commands
vim.api.nvim_create_user_command("Doc", function(opts)
    local query = opts.args
    if query and query ~= "" then
        M.smart_lookup(query)
    else
        M.smart_lookup()
    end
end, { nargs = "?", desc = "Smart documentation lookup with Zeal/LSP/Man/Web fallback" })

vim.api.nvim_create_user_command("Zeal", function(opts)
    local query = opts.args
    if query and query ~= "" then
        local ft = vim.bo.filetype
        local target_keys = ft_docset_map[ft] or {}
        local prefix = target_keys[1]
        M.open_zeal(query, prefix)
    else
        local word = M.get_selected_or_cursor_word()
        local ft = vim.bo.filetype
        local target_keys = ft_docset_map[ft] or {}
        local prefix = target_keys[1]
        M.open_zeal(word, prefix)
    end
end, { nargs = "?", desc = "Open query in Zeal" })

vim.api.nvim_create_user_command("DocWeb", function(opts)
    local query = (opts.args and opts.args ~= "") and opts.args or M.get_selected_or_cursor_word()
    M.open_web(query)
end, { nargs = "?", desc = "Search online documentation" })

vim.api.nvim_create_user_command("DocTelescope", function()
    M.telescope_zeal()
end, { desc = "Fuzzy find docset symbols with Telescope" })

return M
