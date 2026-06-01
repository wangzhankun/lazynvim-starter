-- 让 pyright 自动检测项目虚拟环境中的 Python 解释器
-- 解决 "could not be resolved" 的问题
return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        pyright = {
          settings = {
            python = {
              analysis = {
                -- 自动搜索虚拟环境
                autoSearchPaths = true,
                -- 使用项目中的 Python 解释器
                useLibraryCodeForTypes = true,
                diagnosticMode = "openFilesOnly",
              },
            },
          },
          -- 自动检测 venv: .venv, venv, env 等目录
          before_init = function(_, config)
            local path = vim.fn.getcwd()
            local venv_paths = {
              path .. "/.venv/bin/python",
              path .. "/venv/bin/python",
              path .. "/env/bin/python",
            }
            for _, p in ipairs(venv_paths) do
              if vim.fn.filereadable(p) == 1 then
                config.settings.python.pythonPath = p
                break
              end
            end
          end,
        },
      },
    },
  },
}
