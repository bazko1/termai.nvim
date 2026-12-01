local M = {}

-- set to bash script for testing
-- local dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
--  dir .. "../bash.sh"
M.TERM_APP = "claude"
M.TERM_APP_ARGS = "--model claude-opus-4-8 --effort xhigh --fallback-model claude-opus-4-8 --verbose"
M.TERM_NAME = "term-ai"
M.PROMPT_NAME = "prompt-ai"

M.last_prompt = ""
M.scroll_enabled = true

M.get_term_buf = function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if
            vim.api.nvim_buf_is_valid(b)
            and vim.bo[b].buftype == "terminal"
            and vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t") == M.TERM_NAME
        then
            return b
        end
    end
    return nil
end

M.get_channel = function(term)
    if not term then
        return
    end
    local chan = vim.bo[term].channel
    if vim.api.nvim_get_chan_info(chan)["pty"] == "" then
        return
    end
    return chan
end

M.send_prompt = function(prompt)
    if not prompt then
        return
    end
    local chan = M.get_channel(M.get_term_buf())
    if not chan then
        return
    end

    vim.fn.chansend(chan, prompt)
    vim.defer_fn(function()
        vim.fn.chansend(chan, "\r")
    end, 100)
end

-- Returns `preferred` if it is a valid non-floating window, otherwise the
-- first non-floating window in the current tabpage.
M.regular_win = function(preferred)
    local function is_regular(w)
        return w and vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_config(w).relative == ""
    end
    if is_regular(preferred) then
        return preferred
    end
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if is_regular(w) then
            return w
        end
    end
end

-- Send `prompt` to the term-ai session, showing it in a vsplit if it is not
-- visible, or start a new session with `prompt` if none exists.
M.deliver_prompt = function(prompt)
    local existing_term = M.get_term_buf()
    if not existing_term then
        M.open_term(prompt, true)
        return
    end

    local term_win
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(w) == existing_term then
            term_win = w
            break
        end
    end
    if not term_win then
        vim.cmd("vsplit")
        vim.api.nvim_set_current_buf(existing_term)
    end
    M.attach_autoscroll(existing_term)
    local chan = M.get_channel(existing_term)
    if not chan then
        return
    end
    vim.fn.chansend(chan, prompt)
    vim.defer_fn(function()
        vim.fn.chansend(chan, "\r")
    end, 100)
end

-- opts.placeholder: prefill the prompt with the current file:line (new session only)
-- opts.continuous: keep the prompt float open after sending and just clear it
M.open_float = function(opts)
    opts = opts or {}
    local source_name = vim.api.nvim_buf_get_name(0)
    local existing = vim.fn.bufnr(M.PROMPT_NAME)
    local buf

    -- TODO: deteck asking for input and possibly end of activity
    -- local function attach_input_notify(term_buf)
    --     if vim.b[term_buf].claude_notify then
    --         return
    --     end
    --     vim.b[term_buf].claude_notify = true
    --     vim.api.nvim_buf_attach(term_buf, false, {
    --         on_reload = function(...)
    --             vim.print(...)
    --         end,
    --         on_lines = function(_, buf_, changenr, firstline, _, new_lastline, byte_count)
    --             -- vim.print(...)
    --             -- local changed_lines = vim.api.nvim_buf_get_lines(buf_, firstline, new_lastline, true)
    --             -- -- local lines = vim.api.nvim_buf_get_lines(buf_, start, end_, true)
    --             -- -- vim.print("read ", byte_count, "bytes :=", changed_lines)
    --             -- vim.schedule(function()
    --             -- 	if not vim.api.nvim_buf_is_valid(term_buf) then
    --             -- 		return
    --             -- 	end
    --             -- 	local line_count = vim.api.nvim_buf_line_count(term_buf)
    --             -- 	local current_win = vim.api.nvim_get_current_win()
    --             -- end)
    --         end,
    --     })
    -- end

    if existing ~= -1 and vim.api.nvim_buf_is_valid(existing) then
        buf = existing
        -- prompt float already open (e.g. left open in continuous mode): focus it
        for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            if vim.api.nvim_win_get_buf(w) == buf then
                vim.b[buf].termai_continuous = opts.continuous == true
                vim.api.nvim_set_current_win(w)
                vim.cmd("startinsert!")
                return
            end
        end
    else
        buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_option_value("buftype", "acwrite", { buf = buf, scope = "local" })
        vim.api.nvim_buf_set_name(buf, M.PROMPT_NAME)

        vim.api.nvim_create_autocmd("BufWriteCmd", {
            buffer = buf,
            callback = function()
                local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
                local prompt = table.concat(lines, "\n")
                local continuous = vim.b[buf].termai_continuous
                local source_win = vim.b[buf].termai_source_win

                if continuous then
                    if prompt:match("^%s*$") then
                        return
                    end
                    -- keep the float open, only clear the input
                    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
                    vim.bo[buf].modified = false
                else
                    vim.api.nvim_win_close(0, true)
                    vim.api.nvim_buf_delete(buf, { force = true })
                end

                -- open/split the terminal from a regular window, not from the float
                local target_win = M.regular_win(source_win) or vim.api.nvim_get_current_win()
                vim.api.nvim_win_call(target_win, function()
                    M.deliver_prompt(prompt)
                end)
            end,
        })

        vim.keymap.set("n", "<CR>", "<cmd>w<CR>", { buffer = buf })

        -- vim.keymap.set("n", "<Esc><Esc>", function()
        --     vim.api.nvim_win_close(0, true)
        --     vim.api.nvim_buf_delete(buf, { force = true })
        -- end, { buffer = buf })
    end

    if source_name ~= "" and M.get_term_buf() == nil and opts.placeholder then
        local filename = vim.fn.fnamemodify(source_name, ":.")
        local line = vim.fn.line(".")
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "I am working on file `" .. filename .. ":" .. line .. "`. " })
    end

    vim.b[buf].termai_continuous = opts.continuous == true
    vim.b[buf].termai_source_win = vim.api.nvim_get_current_win()

    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = math.floor(vim.o.columns * 0.6),
        height = math.floor(vim.o.lines * 0.4),
        col = math.floor(vim.o.columns * 0.2),
        row = math.floor(vim.o.lines * 0.2),
        border = "rounded",
        title = " Type prompt, then :w ",
        title_pos = "center",
    })
    vim.api.nvim_set_option_value("filetype", "markdown", { buf = buf, scope = "local" })
    vim.api.nvim_set_option_value("wrap", true, { win = win, scope = "local" })
    vim.api.nvim_set_option_value("linebreak", true, { win = win, scope = "local" })
    vim.api.nvim_set_option_value(
        "statusline",
        " %{mode()=='n'?'NORMAL':'INSERT'} %=term-ai prompt ",
        { win = win, scope = "local" }
    )
    vim.cmd("startinsert!")
end

M.open_term = function(prompt, split)
    local prev_win = vim.api.nvim_get_current_win()
    if split then
        vim.cmd("vsplit | enew")
    else
        local buf = vim.api.nvim_create_buf(true, false)
        vim.api.nvim_win_set_buf(0, buf)
    end
    local args = { M.TERM_APP }
    for arg in string.gmatch(M.TERM_APP_ARGS, "%S+") do
        table.insert(args, arg)
    end
    table.insert(args, prompt)
    vim.fn.jobstart(args, { term = true })
    local termwin = vim.api.nvim_get_current_win()
    local termbuf = vim.api.nvim_get_current_buf()
    vim.api.nvim_set_option_value("number", false, { win = termwin, scope = "local" })
    vim.api.nvim_set_option_value("filetype", "markdown", { buf = termbuf, scope = "local" })
    vim.api.nvim_buf_set_name(termbuf, M.TERM_NAME)
    M.attach_autoscroll(termbuf)
    vim.api.nvim_set_current_win(prev_win)

    return termbuf
end

-- Watch the term-ai buffer for `pattern` (Lua pattern) and call `on_match`
-- once when it appears. The changed lines are joined and stripped of all
-- non-alphanumeric characters before matching, since the TUI wraps and pads
-- output to the window width — so pass patterns without spaces or
-- punctuation, e.g. "Copiedtoclipboard". Gives up after `opts.timeout_ms`
-- (default 10000) and calls `opts.on_timeout` instead.
-- Returns false when there is no active term-ai session.
M.wait_for_output = function(pattern, on_match, opts)
    opts = opts or {}
    local term_buf = M.get_term_buf()
    if not term_buf then
        return false
    end

    local done = false
    local function finish(cb)
        if done then
            return
        end
        done = true
        if cb then
            vim.schedule(cb)
        end
    end

    vim.api.nvim_buf_attach(term_buf, false, {
        -- on_lines runs under textlock, so only read here and schedule the rest
        on_lines = function(_, buf, _, firstline, _, new_lastline)
            if done then
                return true -- detach
            end
            local lines = vim.api.nvim_buf_get_lines(buf, firstline, new_lastline, false)
            local text = table.concat(lines, ""):gsub("%W", "")
            if text:find(pattern) then
                finish(on_match)
                return true
            end
        end,
        on_detach = function()
            done = true
        end,
    })

    vim.defer_fn(function()
        finish(opts.on_timeout)
    end, opts.timeout_ms or 10000)

    return true
end

M.attach_autoscroll = function(term_buf)
    if vim.b[term_buf].termai_autoscroll then
        return
    end
    vim.b[term_buf].termai_autoscroll = true
    vim.api.nvim_buf_attach(term_buf, false, {
        on_lines = function()
            vim.schedule(function()
                if not vim.api.nvim_buf_is_valid(term_buf) or not M.scroll_enabled then
                    return
                end
                local line_count = vim.api.nvim_buf_line_count(term_buf)
                local current_win = vim.api.nvim_get_current_win()
                for _, w in ipairs(vim.api.nvim_list_wins()) do
                    if vim.api.nvim_win_get_buf(w) == term_buf and w ~= current_win then
                        pcall(vim.api.nvim_win_set_cursor, w, { line_count, 0 })
                    end
                end
            end)
        end,
    })
end

return M
