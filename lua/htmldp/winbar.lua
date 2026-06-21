-- lua/htmldp/winbar.lua
-- winbar 长驻显示预览 URL、快捷键、autocmd、自动保存
-- 模式与 mkdp/winbar.lua 一致

local M = {}

--- 防止同一 nvim 实例内重复启动 server
local server_starting = false

--- 生成 winbar 字符串
---@param url string
---@return string
local function winbar_text(url)
  return "%#HtmlPreviewUrl# 󰖟  HTML Preview: " .. url .. " %*"
end

--- 设置当前 buffer 的 winbar 显示预览 URL
---@param url string
local function set_winbar(url)
  vim.g.htmldp_preview_url = url
  local text = winbar_text(url)
  local bufnr = vim.api.nvim_get_current_buf()
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    vim.api.nvim_set_option_value("winbar", text, { win = win })
  end
end

--- 复制预览 URL 到剪贴板（OSC 52）
local function open_preview_url()
  local url = vim.g.htmldp_preview_url
  if type(url) ~= "string" or url == "" then
    vim.notify("[html-preview] no preview URL available", vim.log.levels.WARN)
    return
  end
  vim.fn.setreg("+", url)
  vim.fn.setreg("*", url)
  vim.notify("[html-preview] URL copied to clipboard: " .. url, vim.log.levels.INFO)
end

--- 启动预览并设置 winbar
local function start_preview()
  if server_starting then
    return
  end
  server_starting = true

  local filepath = vim.api.nvim_buf_get_name(0)
  if filepath == "" then
    server_starting = false
    return
  end

  local htmldp = require("htmldp")
  local url = htmldp.start(filepath)
  if url then
    set_winbar(url)
  end
  server_starting = false
end

--- 停止预览并清除 winbar
local function stop_preview()
  local htmldp = require("htmldp")
  htmldp.stop()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    local ft = vim.api.nvim_get_option_value("filetype", { buf = buf })
    if ft == "html" then
      vim.api.nvim_set_option_value("winbar", "", { win = win })
    end
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("HtmldpWinbar", { clear = true })

  -- 打开 html 文件时启动预览
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    pattern = { "*.html", "*.htm" },
    callback = start_preview,
  })

  -- winbar 长驻：切换分屏/重新打开文件时仍显示预览 URL
  vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter" }, {
    group = group,
    pattern = { "*.html", "*.htm" },
    callback = function()
      local url = vim.g.htmldp_preview_url
      if type(url) == "string" and url ~= "" then
        vim.wo.winbar = winbar_text(url)
      end
    end,
  })

  -- HTML/CSS/JS 自动保存（live-preview 需要 save 才刷新）
  vim.api.nvim_create_autocmd({ "InsertLeavePre", "TextChanged" }, {
    group = group,
    pattern = { "*.html", "*.htm", "*.css", "*.js" },
    callback = function()
      if vim.bo.modifiable and vim.bo.modified then
        vim.cmd("silent! write")
      end
    end,
  })

  -- 命令和快捷键（VimEnter 确保插件已加载）
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function()
      vim.api.nvim_create_user_command("HtmlPreviewOpen", open_preview_url, {})
      vim.api.nvim_create_user_command("HtmlPreviewStop", stop_preview, {})
      vim.keymap.set("n", "<leader>hp", open_preview_url, { desc = "Copy HTML preview URL to clipboard" })
    end,
  })

  -- 配色
  vim.api.nvim_set_hl(0, "HtmlPreviewUrl", { fg = "#a6e3a1", bold = true })
end

return M
