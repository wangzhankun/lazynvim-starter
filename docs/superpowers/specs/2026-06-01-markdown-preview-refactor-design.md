# Markdown Preview 重构设计

## 目标

重构 markdown-preview.nvim 的配置代码，聚焦两个方向：

1. **启动性能（A）**：将 patch 系统从每次 `init` 执行改为 `build` 阶段执行，消除每次打开 md 文件时的 I/O 开销
2. **代码可维护性（B）**：将 643 行单文件拆分为职责清晰的模块，JS 代码从 Lua 字符串中抽离为独立文件

## 文件结构

```
lua/
├── plugins/
│   └── markdown.lua          # 精简后：只注册插件 + require 各模块
└── mkdp/
    ├── README.md             # 说明此目录的用途和设计决策
    ├── init.lua              # 全局配置（g:mkdp_* 变量、preview_options）
    ├── patches.lua           # build 函数：所有 patch 逻辑
    └── winbar.lua            # winbar autocmd、URL 显示、高亮、StopX 命令

assets/
├── mkdp.css                  # 保持不变
└── js/
    ├── copy-btn.js           # 代码块复制按钮
    ├── viewer.js             # 图片查看器
    ├── export-html.js        # 导出 HTML
    └── auto-toc.js           # 自动 TOC
```

## 模块职责

### `lua/plugins/markdown.lua`

精简为插件注册入口，不再包含任何业务逻辑：

```lua
return {
  {
    "iamcco/markdown-preview.nvim",
    build = function() require("mkdp.patches").apply() end,
    init = function()
      require("mkdp").setup()
      require("mkdp.winbar").setup()
    end,
  },
}
```

### `lua/mkdp/init.lua`

- 设置所有 `vim.g.mkdp_*` 全局变量
- 设置 `vim.g.mkdp_preview_options`
- 设置 `vim.g.mkdp_markdown_css` 路径
- 设置 `vim.g.mkdp_browserfunc`（Vimscript 函数 `_MkdpHandleUrl` 改为 Lua 实现）

### `lua/mkdp/patches.lua`

- 导出 `apply()` 函数，供 `build` 调用
- 读取 `assets/js/*.js` 文件内容，注入到 `index.html`
- 修复 `routes.js`（SPA 路由 + PlantUML 反代）
- 修复 `index.js`（URL 改写 bug）
- 所有 patch 带 marker 标记，支持幂等执行和版本升级

### `lua/mkdp/winbar.lua`

- 创建 `MkdpWinbar` augroup
- `BufWinEnter` 时设置 winbar 显示预览 URL
- `User MarkdownPreviewStop` 时清除 winbar
- 创建 `MarkdownPreviewStopX` 用户命令
- 设置 `MarkdownPreviewUrl` 高亮组

### `lua/mkdp/README.md`

说明此目录的用途：

- 这是自定义模块目录，非 markdown-preview.nvim 插件自带
- 解释为什么需要 patch（mkdp 原生不支持的功能列表）
- 说明 patch 策略：只在 `build` 阶段执行
- 列出各文件职责

### `assets/js/*.js`

每个文件是纯 JavaScript，IIFE 包裹，带 marker 注释：

- `copy-btn.js` — 代码块复制按钮（MutationObserver 监听 + navigator.clipboard）
- `viewer.js` — 图片查看器（viewer.js CDN 加载 + MutationObserver 重建）
- `export-html.js` — 导出完整 HTML（内联 CSS + 图片转 base64 + viewer.js 内嵌）
- `auto-toc.js` — 自动 TOC（MutationObserver 监听 + h1~h6 构建嵌套 ul）

## Patch 策略

| 功能 | 实现方式 | 理由 |
|------|---------|------|
| 代码块复制按钮 | JS 注入 → `build` | mkdp 无对应选项 |
| 图片查看器 | JS 注入 → `build` | mkdp 无对应选项 |
| 导出 HTML | JS 注入 → `build` | mkdp 无对应选项 |
| 自动 TOC | JS 注入 → `build` | mkdp 无对应选项 |
| PlantUML 反代 | routes.js 注入 → `build` | mkdp 无对应选项 |
| SPA 路由修复 | routes.js/index.js 注入 → `build` | mkdp bug，必须 patch |
| 自定义 CSS | `g:mkdp_markdown_css` 选项 | mkdp 原生支持 |
| PlantUML 配置 | `g:mkdp_preview_options.uml` | mkdp 原生支持 |
| TOC 容器类名 | `g:mkdp_preview_options.toc` | mkdp 原生支持 |

## 关键设计决策

### 1. build vs init

所有 patch 从 `init` 移到 `build` 函数。lazy.nvim 在插件安装和每次更新后自动执行 `build`，确保 patch 始终生效。`init` 中不再有任何文件 I/O。

### 2. JS 代码抽离

不再在 Lua 中用字符串拼接 JavaScript，改为从 `assets/js/` 读取独立 `.js` 文件。好处：

- 语法高亮和 lint 支持
- 修改 JS 不需要碰 Lua 代码
- 文件更短，职责更清晰

### 3. Vimscript → Lua

`_MkdpHandleUrl` 函数从 Vimscript 改为 Lua 实现，统一代码风格。

### 4. 幂等 patch

每个 patch 通过 marker 注释（如 `/* MKDP_AUTO_TOC_PATCH */`）检测是否已注入，支持重复执行而不出错。版本升级时通过剥离旧 marker 再注入新版本来处理。

## 不变的部分

- `assets/mkdp.css` — 保持不变
- 所有功能行为 — 与重构前完全一致
- 端口、主题、PlantUML 配置等 — 不变

## 风险

- **低风险**：纯重构，不改变功能行为
- 需要验证 `build` 函数在首次安装和插件更新后正确执行
- 需要验证所有 JS 文件路径在 `build` 阶段可访问（`stdpath("config")` 在 `build` 时可用）
