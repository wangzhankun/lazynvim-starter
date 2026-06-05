-- lua/mkdp/init.lua
-- markdown-preview.nvim 全局配置
-- 所有 vim.g.mkdp_* 变量、preview_options、browserfunc 集中在此

local M = {}

function M.setup()
  -- ------- LiveServer 模式 -------
  vim.g.mkdp_open_to_the_world = 1
  vim.g.mkdp_open_ip = ""
  -- 端口留空，让插件自动分配（8080 + 随机后缀），避免多实例端口冲突
  -- 每个 nvim 实例需要独立的 server（stdin/stdout RPC 1:1 绑定）
  vim.g.mkdp_port = ""
  vim.g.mkdp_echo_preview_url = 1
  vim.g.mkdp_auto_close = 0
  -- 不自动启动，由 winbar.lua 中的 BufReadPost autocmd 统一管理：
  -- 首个 nvim 实例启动 server，后续实例复用已有 server
  vim.g.mkdp_auto_start = 0
  vim.g.mkdp_refresh_slow = 0

  -- ------- 强制使用 light 主题 -------
  vim.g.mkdp_theme = "light"

  -- ------- PlantUML 高清 + 内置 TOC -------
  vim.g.mkdp_preview_options = {
    mkit = vim.empty_dict(),
    katex = vim.empty_dict(),
    uml = {
      imageFormat = "svg",
      server = "http://10.37.102.222:7324",
    },
    maid = vim.empty_dict(),
    disable_sync_scroll = 0,
    sync_scroll_type = "middle",
    hide_yaml_meta = 0,
    sequence_diagrams = vim.empty_dict(),
    flowchart_diagrams = vim.empty_dict(),
    content_editable = false,
    disable_filename = 0,
    toc = {
      listType = "ul",
      containerClass = "table-of-contents",
    },
  }

  -- 注入自定义 CSS
  vim.g.mkdp_markdown_css = vim.fn.stdpath("config") .. "/assets/mkdp.css"

  -- ------- 自定义浏览器处理：不在 server 上打开浏览器，只记录 URL -------
  vim.cmd([[
    function! _MkdpHandleUrl(url) abort
      let g:mkdp_preview_url = a:url
      let l:bufnr = bufnr('%')
      for win in win_findbuf(l:bufnr)
        call setwinvar(win, '&winbar',
          \ '%#MarkdownPreviewUrl# 󰖟  Markdown Preview: ' . a:url . ' %*')
      endfor
      echohl MoreMsg
      echom '[markdown-preview] open in your local browser: ' . a:url
      echohl None
    endfunction
  ]])
  vim.g.mkdp_browserfunc = "_MkdpHandleUrl"
end

return M
