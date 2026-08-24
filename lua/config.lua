local M = {}

M.default_opts = { one = "one" }

M.setup = function(opts)
    local opts = opts or {}
    vim.print("setting opts;=", opts)
    opts = vim.tbl_deep_extend("force", M.default_opts, opts)
    vim.print("has opts", M.default_opts)
end

return M
