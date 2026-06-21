-- lua/plugins/html-preview.lua
-- live-preview.nvim：HTML/CSS/JS 实时预览
-- 1. server 绑定 0.0.0.0:5500，本地浏览器通过 LAN IP 访问
-- 2. 启动后将完整 URL 渲染到 html buffer 的 winbar，长驻显示
--
-- 配置拆分：
--   lua/htmldp/init.lua   — 全局配置（livepreview.config + 启动/停止封装）
--   lua/htmldp/winbar.lua — winbar 显示、快捷键、autocmd
return {
  {
    "brianhuster/live-preview.nvim",
    config = function()
      require("htmldp").setup()
      require("htmldp.winbar").setup()
    end,
  },
}
