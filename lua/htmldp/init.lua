-- lua/htmldp/init.lua
-- live-preview.nvim 全局配置 + 启动/停止封装
-- 绕过 :LivePreview start 命令（会自动打开浏览器），
-- 直接调用 Lua API 并自行构建 URL

local M = {}

local PORT = 5500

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

--- 配置 live-preview.nvim：LAN 绑定 + 禁止自动打开浏览器
function M.setup()
  require("livepreview.config").set({
    port = PORT,
    address = "0.0.0.0",
    browser = "false",
    dynamic_root = false,
    sync_scroll = true,
    picker = "",
  })
end

--- 启动 live-preview server 并返回预览 URL
---@param filepath string 绝对路径
---@return string|nil url 预览 URL，启动失败返回 nil
function M.start(filepath)
  local lp = require("livepreview")
  if lp.is_running() then
    return M.get_preview_url(filepath)
  end

  local ok, err = pcall(lp.start, filepath, PORT)
  if not ok then
    vim.notify("[html-preview] failed to start: " .. tostring(err), vim.log.levels.ERROR)
    return nil
  end

  return M.get_preview_url(filepath)
end

--- 停止 live-preview server
function M.stop()
  local lp = require("livepreview")
  if lp.is_running() then
    lp.close()
  end
  vim.g.htmldp_preview_url = ""
end

--- 根据 filepath 构建预览 URL
---@param filepath string 绝对路径
---@return string url
function M.get_preview_url(filepath)
  local host = get_host_ip()
  local cwd = vim.fs.normalize(vim.uv.cwd() or "")
  local rel = vim.fs.normalize(filepath)
  if rel:sub(1, #cwd) == cwd then
    rel = rel:sub(#cwd + 1)
    if rel:sub(1, 1) == "/" then
      rel = rel:sub(2)
    end
  end
  return ("http://%s:%d/%s"):format(host, PORT, vim.uri_encode(rel))
end

--- server 是否正在运行
---@return boolean
function M.is_running()
  local ok, lp = pcall(require, "livepreview")
  if not ok then
    return false
  end
  return lp.is_running()
end

return M
