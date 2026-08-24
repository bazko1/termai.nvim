local M = {}

-- set to bash script for testing
--  "./bash.sh"
M.TERM_APP = "claude"
M.TERM_NAME = "term-ai"
M.PROMPT_NAME = "prompt-ai"

M.last_prompt = ""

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

M.open_float = function()
    local source_name = vim.api.nvim_buf_get_name(0)
    local existing = vim.fn.bufnr(M.PROMPT_NAME)
    local buf

    local function attach_autoscroll(term_buf)
        if vim.b[term_buf].claude_autoscroll then
            return
        end
        vim.b[term_buf].claude_autoscroll = true
        vim.api.nvim_buf_attach(term_buf, false, {
            on_lines = function()
                vim.schedule(function()
                    if not vim.api.nvim_buf_is_valid(term_buf) then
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
    else
        buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_option_value("buftype", "acwrite", { buf = buf, scope = "local" })
        vim.api.nvim_buf_set_name(buf, M.PROMPT_NAME)

        vim.api.nvim_create_autocmd("BufWriteCmd", {
            buffer = buf,
            once = true,
            callback = function()
                local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
                local prompt = table.concat(lines, "\n")

                vim.api.nvim_win_close(0, true)
                vim.api.nvim_buf_delete(buf, { force = true })
                buf = nil

                local existing_term = M.get_term_buf()

                if existing_term then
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
                        term_win = vim.api.nvim_get_current_win()
                    end
                    attach_autoscroll(existing_term)
                    local chan = M.get_channel(existing_term)
                    if not chan then
                        return
                    end
                    vim.fn.chansend(chan, prompt)
                    vim.defer_fn(function()
                        vim.fn.chansend(chan, "\r")
                    end, 100)
                else
                    local prev_win = vim.api.nvim_get_current_win()
                    vim.cmd("vsplit | enew")
                    vim.fn.jobstart({ M.TERM_APP, prompt }, { term = true })
                    local termwin = vim.api.nvim_get_current_win()
                    local termbuf = vim.api.nvim_get_current_buf()
                    vim.api.nvim_set_option_value("number", false, { win = termwin, scope = "local" })
                    vim.api.nvim_set_option_value("filetype", "markdown", { buf = termbuf, scope = "local" })
                    vim.api.nvim_buf_set_name(termbuf, M.TERM_NAME)
                    attach_autoscroll(termbuf)
                    vim.api.nvim_set_current_win(prev_win)
                end
            end,
        })

        vim.keymap.set("n", "<CR>", "<cmd>w<CR>", { buffer = buf })

        vim.keymap.set("n", "<Esc><Esc>", function()
            vim.api.nvim_win_close(0, true)
            vim.api.nvim_buf_delete(buf, { force = true })
        end, { buffer = buf })
    end

    if source_name ~= "" and M.get_term_buf() == nil then
        local filename = vim.fn.fnamemodify(source_name, ":.")
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "I am working on file `" .. filename .. "`. " })
    end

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
    vim.api.nvim_set_option_value("statusline", " %{mode()=='n'?'NORMAL':'INSERT'} ", { win = win, scope = "local" })
    vim.cmd("startinsert!")
end

return M
