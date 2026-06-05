-- lua/mkdp/winbar.lua
-- winbar 长驻显示预览 URL、StopX 命令、高亮组
-- 每个 nvim 实例启动独立的 markdown-preview server（stdin/stdout RPC 1:1 绑定）
-- 插件自动分配不同端口，避免多实例冲突

local M = {}

--- 防止同一 nvim 实例内重复调用 MarkdownPreview 导致 EADDRINUSE
--- MarkdownPreview 异步启动 node server，在 server 绑定端口前 port_in_use() 仍返回 false
local server_starting = false

--- 获取本机对外 IP（优先取非 loopback 的 IPv4）
---@return string
local function get_host_ip()
  local out = vim.fn.system(
    "ip -4 addr show scope global 2>/dev/null | grep -oP 'inet \\K[\\d.]+' | head -1"
  )
  local ip = vim.trim(out)
  if ip ~= "" then
    return ip
  end
  return "127.0.0.1"
end

--- 用本地浏览器打开预览 URL（远程 server 场景：复制到剪贴板 + echo 提示）
local function open_preview_url()
  local url = vim.g.mkdp_preview_url
  if type(url) ~= "string" or url == "" then
    vim.notify("[markdown-preview] no preview URL available", vim.log.levels.WARN)
    return
  end
  -- 复制到系统剪贴板（+ 寄存器），方便本地浏览器粘贴
  vim.fn.setreg("+", url)
  vim.fn.setreg("*", url)
  vim.notify("[markdown-preview] URL copied to clipboard: " .. url, vim.log.levels.INFO)
end

--- 生成 winbar 字符串
---@param url string
---@return string
local function winbar_text(url)
  return "%#MarkdownPreviewUrl# 󰖟  Markdown Preview: " .. url .. " %*"
end

--- 设置当前 buffer 的 winbar 显示预览 URL
---@param url string
local function set_winbar(url)
  vim.g.mkdp_preview_url = url
  local text = winbar_text(url)
  local bufnr = vim.api.nvim_get_current_buf()
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    vim.api.nvim_set_option_value("winbar", text, { win = win })
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("MkdpWinbar", { clear = true })

  -- 打开 markdown 文件时启动预览
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    pattern = { "*.md", "*.markdown", "*.mdx" },
    callback = function()
      if server_starting then
        -- 本实例已拥有 server，再次调用 MarkdownPreview 切换到新 buffer
        vim.cmd("MarkdownPreview")
      else
        -- 启动本实例的 server（插件自动分配端口，不会冲突）
        server_starting = true
        vim.cmd("MarkdownPreview")
      end
    end,
  })

  -- winbar 长驻：切换分屏/重新打开文件时仍显示预览 URL
  vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter" }, {
    group = group,
    pattern = { "*.md", "*.markdown", "*.mdx" },
    callback = function()
      local url = vim.g.mkdp_preview_url
      if type(url) == "string" and url ~= "" then
        vim.wo.winbar = winbar_text(url)
      end
    end,
  })

  -- 停止预览时清除 winbar 与缓存的 URL
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MarkdownPreviewStop",
    callback = function()
      vim.g.mkdp_preview_url = ""
      for _, win in ipairs(vim.api.nvim_get_current_win() and vim.api.nvim_list_wins() or {}) do
        local buf = vim.api.nvim_win_get_buf(win)
        local ft = vim.api.nvim_get_option_value("filetype", { buf = buf })
        if ft == "markdown" or ft == "markdown.mdx" then
          vim.api.nvim_set_option_value("winbar", "", { win = win })
        end
      end
    end,
  })

  -- :MarkdownPreviewStopX：停止当前实例 + 清理 winbar + 杀掉所有 server 进程
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function()
      vim.api.nvim_create_user_command("MarkdownPreviewStopX", function()
        vim.cmd("MarkdownPreviewStop")
        vim.api.nvim_exec_autocmds("User", { pattern = "MarkdownPreviewStop" })
        vim.fn.jobstart("pkill -f '[m]arkdown-preview-linux'", { detach = true })
      end, {})
    end,
  })

  -- 快捷键：<leader>mp 复制预览 URL 到剪贴板
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function()
      vim.api.nvim_create_user_command("MarkdownPreviewOpen", open_preview_url, {})
      vim.keymap.set("n", "<leader>mp", open_preview_url, { desc = "Copy markdown preview URL to clipboard" })
    end,
  })

  -- 配色
  vim.api.nvim_set_hl(0, "MarkdownPreviewUrl", { fg = "#a6e3a1", bold = true })
end

return M
