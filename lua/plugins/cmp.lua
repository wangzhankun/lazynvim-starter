-- Tab 确认补全，Enter 不触发补全
return {
  {
    "saghen/blink.cmp",
    opts = {
      keymap = {
        preset = "default",
        ["<Tab>"] = { "select_and_accept" },
        ["<CR>"] = {},
      },
    },
  },
}
