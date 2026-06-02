-- lua/mkdp/patches.lua
-- markdown-preview.nvim 前端 patch 系统
-- 在 build 阶段执行（插件安装/更新时），避免每次启动 I/O
-- JS 代码从 assets/js/*.js 读取，不再硬编码在 Lua 中
--
-- 版本管理：PATCH_VERSION 递增时，所有旧注入会被清理并重新注入

local M = {}

local PATCH_VERSION = 1

--- 读取 JS 文件内容，包裹为 <script> 标签
---@param filename string JS 文件名（不含路径）
---@return string|nil
local function read_js(filename)
  local path = vim.fn.stdpath("config") .. "/assets/js/" .. filename
  if vim.fn.filereadable(path) ~= 1 then
    vim.notify("[mkdp] JS file not found: " .. path, vim.log.levels.WARN)
    return nil
  end
  local lines = vim.fn.readfile(path)
  return "<script>" .. table.concat(lines, "\n") .. "</script>"
end

--- 检查文件是否已包含指定 marker
---@param filepath string
---@param marker string
---@return boolean
local function has_marker(filepath, marker)
  if vim.fn.filereadable(filepath) ~= 1 then
    return false
  end
  local content = table.concat(vim.fn.readfile(filepath, "b"), "\n")
  return content:find(marker, 1, true) ~= nil
end

--- 向 index.html 注入 JS 脚本（幂等：通过 marker 检测）
---@param plugin_root string
---@param js_file string JS 文件名
---@param marker string 用于检测是否已注入的标记
local function inject_js(plugin_root, js_file, marker)
  local html_path = plugin_root .. "/app/out/index.html"
  if vim.fn.filereadable(html_path) ~= 1 then
    return
  end

  -- 已注入则跳过
  local raw = table.concat(vim.fn.readfile(html_path, "b"), "\n")
  if raw:find(marker, 1, true) then
    return
  end

  local js = read_js(js_file)
  if not js then
    return
  end

  local patched = raw:gsub("</body>", js .. "</body>", 1)
  vim.fn.writefile(vim.split(patched, "\n", { plain = true }), html_path, "b")
  vim.notify("[mkdp] index.html patched: " .. js_file .. " injected", vim.log.levels.INFO)
end

--- 清理旧版本注入（用于升级场景）
---@param plugin_root string
---@param old_marker string 旧版本 marker
local function remove_old_injection(plugin_root, old_marker)
  local html_path = plugin_root .. "/app/out/index.html"
  if vim.fn.filereadable(html_path) ~= 1 then
    return
  end
  local raw = table.concat(vim.fn.readfile(html_path, "b"), "\n")
  if not raw:find(old_marker, 1, true) then
    return
  end
  -- 移除包含旧 marker 的整个 <script> 块
  raw = raw:gsub("<script>/%* " .. vim.pesc(old_marker) .. " %*/.-</script>", "")
  -- 也移除 viewer.js CDN 引用（旧版）
  if old_marker == "MKDP_IMG_VIEWER_PATCH" then
    raw = raw:gsub('<script src="https://cdn%.jsdelivr%.net/npm/viewerjs[^"]*"></script>%s*', "")
  end
  vim.fn.writefile(vim.split(raw, "\n", { plain = true }), html_path, "b")
end

--- Patch routes.js: SPA 路由修复 + PlantUML 反代
---@param plugin_root string
local function patch_routes(plugin_root)
  local routes_path = plugin_root .. "/app/routes.js"
  if vim.fn.filereadable(routes_path) ~= 1 then
    return
  end

  local lines = vim.fn.readfile(routes_path)

  -- (a) SPA 路由修复：添加 /<digits> 兜底路由
  local marker_route = "MKDP_BUFNR_ROUTE_PATCH"
  if not has_marker(routes_path, marker_route) then
    local patched, inserted = {}, false
    for _, l in ipairs(lines) do
      table.insert(patched, l)
      if (not inserted) and l:find("// /page/:number", 1, true) then
        table.insert(patched, "// " .. marker_route)
        table.insert(patched, "use((req, res, next) => {")
        table.insert(patched, "  if (/^\\/\\d+$/.test(req.asPath)) {")
        table.insert(patched, "    return fs.createReadStream('./out/index.html').pipe(res)")
        table.insert(patched, "  }")
        table.insert(patched, "  next()")
        table.insert(patched, "})")
        table.insert(patched, "")
        inserted = true
      end
    end
    if inserted then
      vim.fn.writefile(patched, routes_path)
      vim.notify("[mkdp] routes.js patched: SPA route fix", vim.log.levels.INFO)
    end
    lines = patched -- 更新 lines 供后续 patch 使用
  end

  -- (b) PlantUML 反代路由
  local marker_proxy = "MKDP_PLANTUML_PROXY_PATCH"
  if not has_marker(routes_path, marker_proxy) then
    local snippet = {
      "// " .. marker_proxy,
      "use((req, res, next) => {",
      "  if (!/^\\/_plantuml_proxy(\\/|$)/.test(req.asPath)) return next()",
      "  const http = require('http')",
      "  const rest = req.asPath.replace(/^\\/_plantuml_proxy/, '') || '/'",
      "  const upstream = http.request({",
      "    host: '127.0.0.1', port: 7324, path: rest, method: 'GET',",
      "  }, ur => {",
      "    res.statusCode = ur.statusCode || 502",
      "    if (ur.headers['content-type']) res.setHeader('content-type', ur.headers['content-type'])",
      "    res.setHeader('access-control-allow-origin', '*')",
      "    ur.pipe(res)",
      "  })",
      "  upstream.on('error', err => {",
      "    res.statusCode = 502",
      "    res.end('plantuml proxy: ' + err.message)",
      "  })",
      "  upstream.end()",
      "})",
      "",
    }
    local patched, inserted = {}, false
    for _, l in ipairs(lines) do
      if (not inserted) and l:find("// /_next/path", 1, true) then
        for _, s in ipairs(snippet) do
          table.insert(patched, s)
        end
        inserted = true
      end
      table.insert(patched, l)
    end
    if inserted then
      vim.fn.writefile(patched, routes_path)
      vim.notify("[mkdp] routes.js patched: PlantUML proxy injected", vim.log.levels.INFO)
    end
  end
end

--- Patch index.js: 阻止 URL 被改写为 /<bufnr>
---@param plugin_root string
local function patch_index_js(plugin_root)
  local glob = plugin_root .. "/app/out/_next/static/*/pages/index.js"
  for _, idx in ipairs(vim.fn.glob(glob, false, true)) do
    local content = table.concat(vim.fn.readfile(idx, "b"), "\n")
    local needle = 'replaceState(null,"","/".concat(e))'
    local replacement = 'replaceState(null,"","/page/".concat(e))'
    if content:find(needle, 1, true) then
      content = content:gsub(vim.pesc(needle), replacement)
      vim.fn.writefile(vim.split(content, "\n", { plain = true }), idx, "b")
      vim.notify("[mkdp] index.js patched: keep /page/<bufnr> in URL", vim.log.levels.INFO)
    end
  end
end

--- 主入口：应用所有 patch
function M.apply()
  local plugin_root = vim.fn.stdpath("data") .. "/lazy/markdown-preview.nvim"

  -- 1. routes.js patch（SPA 路由 + PlantUML 反代）
  patch_routes(plugin_root)

  -- 2. index.js patch（URL 改写修复）
  patch_index_js(plugin_root)

  -- 3. index.html JS 注入
  local html_path = plugin_root .. "/app/out/index.html"
  if vim.fn.filereadable(html_path) ~= 1 then
    return
  end

  local raw = table.concat(vim.fn.readfile(html_path, "b"), "\n")

  -- 版本检查：若版本不匹配，清除所有旧注入后重新注入
  local version_marker = "MKDP_PATCH_VERSION:" .. PATCH_VERSION
  local current_version = raw:match("MKDP_PATCH_VERSION:(%d+)")
  if current_version and tonumber(current_version) == PATCH_VERSION then
    vim.notify("[mkdp] patches up to date (v" .. PATCH_VERSION .. ")", vim.log.levels.INFO)
    return
  end

  if current_version then
    vim.notify("[mkdp] patch version changed (v" .. current_version .. " -> v" .. PATCH_VERSION .. "), re-injecting", vim.log.levels.INFO)
    -- 清除所有旧注入的 <script> 块（以 /* MKDP_ 开头的 marker）
    raw = raw:gsub("<script>/%* MKDP_[^%*]*%*/.-</script>", "")
    -- 清除旧版本标记
    raw = raw:gsub("<!%-%- MKDP_PATCH_VERSION:%d+ %-%->", "")
    -- 清除 viewer.js CDN 引用
    raw = raw:gsub('<script src="https://cdn%.jsdelivr%.net/npm/viewerjs[^"]*"></script>%s*', "")
  end

  -- 注入 viewer.js CDN 引用
  if not raw:find("viewerjs@1.11.7", 1, true) then
    local viewer_cdn = '<script src="https://cdn.jsdelivr.net/npm/viewerjs@1.11.7/dist/viewer.min.js"></script>'
    raw = raw:gsub("</body>", viewer_cdn .. "</body>", 1)
  end

  -- 注入版本标记
  raw = raw:gsub("</body>", "<!-- MKDP_PATCH_VERSION:" .. PATCH_VERSION .. " --></body>", 1)

  -- 写回
  vim.fn.writefile(vim.split(raw, "\n", { plain = true }), html_path, "b")

  -- 注入各 JS 脚本
  inject_js(plugin_root, "copy-btn.js", "MKDP_COPY_BTN_PATCH")
  inject_js(plugin_root, "viewer.js", "MKDP_IMG_VIEWER_PATCH_V2")
  inject_js(plugin_root, "export-html.js", "MKDP_EXPORT_HTML_PATCH_V3")
  inject_js(plugin_root, "auto-toc.js", "MKDP_AUTO_TOC_PATCH")
  inject_js(plugin_root, "frontmatter.js", "MKDP_FRONTMATTER_PATCH")
end

return M
