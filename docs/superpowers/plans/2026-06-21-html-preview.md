# HTML Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add HTML live preview to Neovim using live-preview.nvim, with winbar URL display and OSC 52 clipboard sync matching the existing mkdp workflow.

**Architecture:** New `lua/htmldp/` module (init.lua + winbar.lua) wraps live-preview.nvim's Lua API, bypassing its `:LivePreview start` command to avoid auto-opening a browser. Instead, we call `require('livepreview').start()` directly, construct the URL ourselves, and display it in the winbar. Auto-save on InsertLeave/TextChanged enables near-real-time HTML refresh.

**Tech Stack:** Neovim (LazyVim), live-preview.nvim (brianhuster), Lua, OSC 52 clipboard

## Global Constraints

- All files live under `/data00/home/wangzhankun/.config/nvim/`
- Follow existing mkdp module patterns (init.lua + winbar.lua split)
- LAN binding (`0.0.0.0`) for SSH remote access
- OSC 52 clipboard via `vim.fn.setreg("+", url)` (clipboard provider already configured in options.lua)
- Port 5500 for live-preview (mkdp uses auto-assigned ports, no conflict)
- Winbar highlight group: `HtmlPreviewUrl` with same green color as `MarkdownPreviewUrl` (`#a6e3a1`, bold)
- Auto-save only for HTML/CSS/JS files, not globally

---

### Task 1: Plugin spec — install live-preview.nvim

**Files:**
- Create: `lua/plugins/html-preview.lua`

**Interfaces:**
- Consumes: (none — first task)
- Produces: lazy.nvim plugin spec that loads `brianhuster/live-preview.nvim` and calls `require("htmldp").setup()` + `require("htmldp.winbar").setup()` in `config`

- [ ] **Step 1: Create plugin spec file**

```lua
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
```

- [ ] **Step 2: Verify file syntax**

Run: `luac -p /data00/home/wangzhankun/.config/nvim/lua/plugins/html-preview.lua`
Expected: no output (syntax OK)

- [ ] **Step 3: Commit**

```bash
git add lua/plugins/html-preview.lua
git commit -m "feat: 添加 live-preview.nvim 插件声明"
```

---

### Task 2: htmldp/init.lua — config + start/stop wrapper

**Files:**
- Create: `lua/htmldp/init.lua`

**Interfaces:**
- Consumes: `require('livepreview')` (from live-preview.nvim), `require('livepreview.config')`
- Produces: `require("htmldp").setup()` — configures live-preview.nvim with LAN binding and disabled browser; `require("htmldp").start(filepath)` — starts server and returns URL string; `require("htmldp").stop()` — stops server; `require("htmldp").get_preview_url()` — returns current URL; `require("htmldp").is_running()` — returns boolean

- [ ] **Step 1: Create htmldp/init.lua**

```lua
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
    -- server 已在运行，只更新 URL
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
```

- [ ] **Step 2: Verify file syntax**

Run: `luac -p /data00/home/wangzhankun/.config/nvim/lua/htmldp/init.lua`
Expected: no output (syntax OK)

- [ ] **Step 3: Commit**

```bash
git add lua/htmldp/init.lua
git commit -m "feat: 添加 htmldp/init.lua — live-preview 配置与启动/停止封装"
```

---

### Task 3: htmldp/winbar.lua — winbar + keymaps + autocmds + auto-save

**Files:**
- Create: `lua/htmldp/winbar.lua`

**Interfaces:**
- Consumes: `require("htmldp").start(filepath)` → returns URL string; `require("htmldp").stop()`; `require("htmldp").is_running()` → boolean
- Produces: `require("htmldp.winbar").setup()` — registers all autocmds, commands, keymaps, highlight group

- [ ] **Step 1: Create htmldp/winbar.lua**

```lua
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
```

- [ ] **Step 2: Verify file syntax**

Run: `luac -p /data00/home/wangzhankun/.config/nvim/lua/htmldp/winbar.lua`
Expected: no output (syntax OK)

- [ ] **Step 3: Commit**

```bash
git add lua/htmldp/winbar.lua
git commit -m "feat: 添加 htmldp/winbar.lua — winbar 显示、快捷键、自动保存"
```

---

### Task 4: Integration test — manual verification

**Files:**
- No new files

**Interfaces:**
- Consumes: All previous tasks

- [ ] **Step 1: Restart Neovim and verify plugin installs**

Run: `nvim --headless "+Lazy! sync" +qa`
Expected: live-preview.nvim installs successfully

- [ ] **Step 2: Open an HTML file and verify auto-start**

Run: `nvim test.html` (create a simple test.html first)
Expected:
  - Winbar shows `HTML Preview: http://10.x.x.x:5500/test.html`
  - Server starts on port 5500

- [ ] **Step 3: Verify clipboard copy**

Press `<leader>hp` in normal mode
Expected: URL copied to clipboard, notification shown

- [ ] **Step 4: Verify live reload**

Edit test.html in insert mode, exit insert mode (triggers auto-save)
Expected: Browser page refreshes with changes

- [ ] **Step 5: Verify stop command**

Run: `:HtmlPreviewStop`
Expected: Server stops, winbar clears

- [ ] **Step 6: Verify no conflict with markdown-preview**

Open a `.md` file, verify markdown-preview still works
Expected: Both previews can run simultaneously

- [ ] **Step 7: Final commit**

```bash
git add -A
git commit -m "feat: HTML 实时预览功能完成 — live-preview.nvim + winbar + OSC 52"
```
