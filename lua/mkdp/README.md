# lua/mkdp/

这是自定义模块目录，**不是** markdown-preview.nvim 插件自带的代码。

## 为什么需要这个目录

markdown-preview.nvim 提供了基础的 Markdown 实时预览功能，但缺少以下能力：

| 功能 | 实现方式 | 原因 |
|------|---------|------|
| 自动 TOC 目录 | JS 注入 index.html | mkdp 需要手动写 `[[toc]]` |
| 代码块复制按钮 | JS 注入 index.html | mkdp 无此功能 |
| 图片查看器（缩放/拖拽） | JS 注入 index.html | mkdp 无此功能 |
| 导出完整 HTML | JS 注入 index.html | mkdp 无此功能 |
| PlantUML 反代 | routes.js 注入 | 解决 CORS 跨域问题 |
| SPA 路由修复 | routes.js/index.js 注入 | mkdp 前端 bug |

## 设计决策

- **Patch 在 `build` 阶段执行**：所有对插件文件的修改只在安装/更新时执行一次，避免每次启动 Neovim 都读写文件
- **JS 代码独立存放**：前端脚本放在 `assets/js/` 目录，Lua 通过 `vim.fn.readfile` 读取后注入，便于维护和语法高亮
- **幂等 patch**：每个 patch 通过 marker 注释检测是否已注入，支持重复执行

## 文件职责

| 文件 | 职责 |
|------|------|
| `init.lua` | 全局配置：`g:mkdp_*` 变量、`preview_options`、`browserfunc` |
| `patches.lua` | `build` 函数：所有前端 patch 逻辑 |
| `winbar.lua` | winbar 显示预览 URL、`MarkdownPreviewStopX` 命令、高亮组 |
