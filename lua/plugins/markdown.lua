-- markdown-preview.nvim：远程 server 上的 LiveServer 预览模式
-- 1. server 启动 HTTP 服务并向外暴露（mkdp_open_to_the_world），本地浏览器直接访问
-- 2. 启动后将完整 URL 渲染到 markdown buffer 的 winbar，长驻显示
--
-- 配置拆分：
--   lua/mkdp/init.lua     — 全局配置（g:mkdp_* 变量、preview_options、browserfunc）
--   lua/mkdp/patches.lua  — build 函数：前端 patch（JS 注入、路由修复）
--   lua/mkdp/winbar.lua   — winbar 显示、StopX 命令、高亮组
--   assets/js/*.js        — 前端脚本（从 Lua 字符串中抽离）
return {
  {
    "iamcco/markdown-preview.nvim",
    build = function()
      require("mkdp.patches").apply()
    end,
    init = function()
      require("mkdp").setup()
      require("mkdp.winbar").setup()
    end,
  },
}
