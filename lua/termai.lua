local M = {}

function M.setup(_)
    -- require("config").setup(cfg)
    local term = require("terminal")

    vim.keymap.set("n", "<leader>ai", function()
        term.open_float({ placeholder = true, continuous = false })
    end, { silent = true })

    -- send yes
    vim.keymap.set("n", "<leader>ay", function()
        term.send_prompt("1")
    end, { silent = true })

    -- send no
    vim.keymap.set("n", "<leader>an", function()
        term.send_prompt("3")
    end, { silent = true })

    vim.api.nvim_create_user_command("TermAIToggleScroll", function()
        term.scroll_enabled = not term.scroll_enabled
        vim.print(term.scroll_enabled)
    end, { nargs = 0 })

    vim.api.nvim_create_user_command("TermAISend", function(opts)
        term.send_prompt(opts.args)
    end, { nargs = 1 })

    vim.api.nvim_create_user_command("TermAIOpen", function(opts)
        if term.get_term_buf() then
            vim.print("term-ai session already exists")
            return
        end
        term.open_term(opts.args)
    end, { nargs = "?" })

    -- TODO: Whenever claude asks for allowing running some script it would be useful to have shortcut for quickly copying it
    -- vim.api.nvim_create_user_command("TermAICopyScript", function(opts)
    -- end, { nargs = 1 })

    vim.api.nvim_create_user_command("TermAIMarkdownResponse", function(opts)
        if not term.get_term_buf() then
            vim.print("No active term-ai session")
            return
        end
        local file_cmd = opts.args ~= "" and (" | file " .. vim.fn.fnameescape(opts.args)) or ""
        term.send_prompt("/copy")
        vim.defer_fn(function()
            vim.cmd(
                "enew |  0put | setlocal buftype=nofile | setlocal bufhidden=hide | setlocal filetype=markdown | setlocal wrap | %s/\\%x00/\r/ge"
                    .. file_cmd
            )
        end, 200)
        -- TODO: probably would be better as not saved, but named file with randomish name and md extension
        -- TODO: makes sense to have special register for that instead of " so that we could even compare if it changed and if not do not execute copy
        -- could consider just opening /tmp/claude-1000/response.md not sure how it maps to multiple claude processes
        -- TODO: wait for copy output text event instead of arbitrary wait or add some kind of observer on register change
    end, { nargs = "?" })

    vim.api.nvim_create_user_command("TermAIInfo", function()
        vim.print(term.TERM_APP)
        local buf = term.get_term_buf()
        if not buf then
            vim.print("No active term-ai session")
            return
        end
        vim.print("uses buffer:= ", buf)
        local chan = term.get_channel(buf)
        if not chan then
            vim.print("Failed to get termai chan info.", buf)
            return
        end
        vim.print(vim.api.nvim_get_chan_info(chan))
    end, {})
end

return M
