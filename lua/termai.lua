local M = {}

function M.setup(_)
    -- require("config").setup(cfg)
    local term = require("terminal")

    vim.keymap.set("n", "<leader>ai", function()
        term.open_float()
    end, { silent = true })

    vim.api.nvim_create_user_command("TermAISend", function(opts)
        term.send_prompt(opts.args)
    end, { nargs = 1 })

    vim.api.nvim_create_user_command("TermAIMarkdownResponse", function()
        term.send_prompt("/copy")
        vim.defer_fn(function()
            vim.cmd(
                "vnew |  0put | setlocal buftype=nofile | setlocal bufhidden=hide | setlocal filetype=markdown | setlocal wrap"
            )
        end, 200)
        -- TODO: probably would be better as not saved, but named file with randomish name and md extension
        -- TODO: makes sense to have special register for that instead of " so that we could even compare if it changed and if not do not execute copy
        -- could consider just opening /tmp/claude-1000/response.md not sure how it maps to multiple claude processes
        -- TODO: wait for copy output text event instead of arbitrary wait or add some kind of observer on register change
    end, { nargs = 0 })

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
