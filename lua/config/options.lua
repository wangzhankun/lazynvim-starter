-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Tab 默认显示为 4 个空格宽度
vim.opt.tabstop = 4 -- 一个 tab 字符显示为 4 列宽
vim.opt.shiftwidth = 4 -- 自动缩进每级 4 个空格
vim.opt.softtabstop = 4 -- 编辑时按 <Tab>/<BS> 视为 4 个空格
vim.opt.expandtab = true -- 输入 tab 时转为空格（如需保留真实 tab，改成 false）
