-- lua/mkdp/winbar.lua
-- winbar 长驻显示预览 URL、StopX 命令、高亮组
-- 多 nvim 实例共用同一 server（端口 8765）：首个实例启动 server，后续实例复用

local M = {}

--- 检查端口是否已被占用（即 server 是否已在运行）
---@return boolean
local function port_in_use()
  local out = vim.fn.system("ss -tlnp 2>/dev/null | grep -q ':8765 ' && echo yes || echo no")
  return vim.trim(out) == "yes"
end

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

--- 设置当前 buffer 的 winbar 显示预览 URL
---@param url string
local function set_winbar(url)
  vim.g.mkdp_preview_url = url
  local bufnr = vim.api.nvim_get_current_buf()
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    vim.api.nvim_set_option_value(
      "winbar",
      "%#MarkdownPreviewUrl# 󰖟  Markdown Preview: " .. url .. " %*",
      { win = win }
    )
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("MkdpWinbar", { clear = true })

  -- 打开 markdown 文件时：若 server 未运行则启动，否则复用已有 server
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    pattern = { "*.md", "*.markdown", "*.mdx" },
    callback = function()
      if port_in_use() then
        -- server 已在运行，直接复用 URL
        local host = get_host_ip()
        local bufnr = vim.api.nvim_get_current_buf()
        local url = "http://" .. host .. ":8765/page/" .. bufnr
        set_winbar(url)
        vim.notify("[markdown-preview] reusing existing server: " .. url, vim.log.levels.INFO)
      else
        -- 首个实例，启动 server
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
        vim.wo.winbar = "%#MarkdownPreviewUrl# 󰖟  Markdown Preview: " .. url .. " %*"
      end
    end,
  })

  -- 停止预览时清除 winbar 与缓存的 URL
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MarkdownPreviewStop",
    callback = function()
      vim.g.mkdp_preview_url = ""
      for _, win in ipairs(vim.api.nvim_list_wins()) do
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
        vim.fn.system("pkill -f markdown-preview-linux")
      end, {})
    end,
  })

  -- 配色
  vim.api.nvim_set_hl(0, "MarkdownPreviewUrl", { fg = "#a6e3a1", bold = true })
end

return M
