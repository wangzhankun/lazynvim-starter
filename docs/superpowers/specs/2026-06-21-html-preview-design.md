# HTML Preview Design

Date: 2026-06-21

## Goal

Add HTML live preview to Neovim, matching the existing markdown-preview (mkdp) workflow: auto-start on file open, winbar URL display, OSC 52 clipboard sync for SSH remote access.

## Plugin Choice

**live-preview.nvim** (brianhuster/live-preview.nvim)

- Pure Lua, no external dependencies
- Supports HTML/CSS/JS with save-to-refresh
- Active development (407 stars, 1594 commits)
- Configurable `address`, `port`, `browser` options

## Architecture

### Module Structure

```
lua/
  mkdp/           (existing, untouched)
  htmldp/         (new module)
    init.lua      (config + start/stop wrapper)
    winbar.lua    (winbar + keymaps + autocmds)
```

### Plugin Spec

```lua
-- lua/plugins/html-preview.lua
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

### Configuration

| Option | Value | Reason |
|--------|-------|--------|
| `address` | `"0.0.0.0"` | LAN binding for SSH remote access |
| `port` | `5500` | Default port, no conflict with mkdp |
| `browser` | `"false"` | Prevent auto-opening browser on remote server |
| `dynamic_root` | `false` | Use cwd as server root |

### URL Construction

After calling `require('livepreview').start(filepath, port)`, construct the URL manually:

```
http://{LAN_IP}:5500/{relative_path_from_cwd}
```

LAN IP is detected via `ip -4 addr show scope global` (same as mkdp).

### Winbar Integration

Reuse mkdp's winbar pattern:

- `BufReadPost *.html,*.htm` -> auto-start `LivePreview start`
- `BufWinEnter/BufEnter/WinEnter *.html,*.htm` -> restore winbar with preview URL
- `User LivePreviewStop` -> clear winbar and cached URL
- Winbar format: `  HTML Preview: http://10.x.x.x:5500/path/to/file.html`

### Keymaps & Commands

| Key/Command | Action |
|-------------|--------|
| `<leader>hp` | Copy preview URL to clipboard (OSC 52) |
| `:HtmlPreviewOpen` | Same as `<leader>hp` |
| `:HtmlPreviewStop` | Stop preview server |

### Auto-Save for Live Refresh

HTML preview only updates on file save. Enable near-real-time refresh:

```lua
vim.o.autowriteall = true
vim.api.nvim_create_autocmd({ 'InsertLeavePre', 'TextChanged' }, {
  pattern = '*.html,*.htm,*.css,*.js',
  callback = function()
    vim.cmd('silent! write')
  end,
})
```

### Start Flow

1. User opens `.html` file
2. `BufReadPost` autocmd triggers
3. Call `require('livepreview').start(filepath, 5500)`
4. Construct URL with LAN IP
5. Store URL in `vim.g.htmldp_preview_url`
6. Set winbar with URL
7. User presses `<leader>hp` to copy URL to local clipboard via OSC 52

### Stop Flow

1. User runs `:HtmlPreviewStop` or buffer closes
2. Call `require('livepreview').close()`
3. Clear winbar and `vim.g.htmldp_preview_url`

### Conflict Avoidance with mkdp

- mkdp uses auto-assigned port (no fixed port), htmldp uses 5500
- mkdp handles `*.md,*.markdown,*.mdx`, htmldp handles `*.html,*.htm`
- No filetype overlap, no port overlap
- Both can run simultaneously

## Limitations

- HTML preview requires file save (not as-you-type like markdown)
- Auto-save only triggers on InsertLeave/TextChanged, not during continuous typing
- `live-preview.nvim` on Linux does not support recursive file watching for subdirectory CSS/JS changes (same libuv limitation as live-server.nvim, but less impactful since we serve from cwd)
