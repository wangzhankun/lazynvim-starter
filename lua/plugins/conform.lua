return {
  "stevearc/conform.nvim",
  opts = {
    formatters = {
      stylua = {
        -- 替换成你自己的stylua绝对路径，用vim.fn.expand可以自动解析~目录
        command = vim.fn.expand("/home/linuxbrew/.linuxbrew/bin/stylua"),
        -- 可选：禁止Conform用Mason安装的stylua，强制用你指定的路径
        mason = false,
      },
    },
  },
}
