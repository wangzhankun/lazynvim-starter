-- 自动检测 PATH 中的 Go 工具（配合 gvm 切换 Go 版本时路径动态变化）
local function find_bin(name)
  local path = vim.fn.exepath(name)
  if path == nil or path == "" then
    return nil
  end
  return path
end

local gopls_path = find_bin("gopls")
local goimports_path = find_bin("goimports")
local gofumpt_path = find_bin("gofumpt")
local golangcilint_path = find_bin("golangci-lint")

return {
  -- 配置 gopls：优先使用 PATH 中的版本
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        gopls = vim.tbl_deep_extend("force", {
          mason = gopls_path == nil, -- PATH 中存在则跳过 mason 安装
        }, gopls_path and { cmd = { gopls_path } } or {}),
      },
    },
  },

  -- conform：让 goimports / gofumpt 也走 PATH
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = vim.tbl_deep_extend("force",
        goimports_path and { goimports = { command = goimports_path } } or {},
        gofumpt_path and { gofumpt = { command = gofumpt_path } } or {}
      ),
    },
  },

  -- mason：只把 PATH 里没有的工具加进 ensure_installed
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      local need = {}
      if not goimports_path then table.insert(need, "goimports") end
      if not gofumpt_path then table.insert(need, "gofumpt") end
      if not golangcilint_path then table.insert(need, "golangci-lint") end
      vim.list_extend(opts.ensure_installed, need)
    end,
  },

  -- nvim-lint：让 golangci-lint 用 PATH 里的版本
  {
    "mfussenegger/nvim-lint",
    opts = function(_, opts)
      if golangcilint_path then
        opts.linters = opts.linters or {}
        opts.linters["golangci-lint"] = vim.tbl_deep_extend(
          "force",
          opts.linters["golangci-lint"] or {},
          { cmd = golangcilint_path }
        )
      end
    end,
  },
}
