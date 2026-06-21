-- :Rsync [path] — 生成 rsync 命令并复制到剪贴板（OSC 52）
-- 将远程文件/文件夹下载到本地 ~/Downloads/<project>/ 下
return {
  {
    "lazy.nvim",
    init = function()
      local function rsync_copy(path)
        local ssh_conn = vim.env.SSH_CONNECTION
        if not ssh_conn then
          vim.notify("Not in SSH environment", vim.log.levels.ERROR)
          return
        end

        -- SSH_CONNECTION: client_ip client_port server_ip server_port
        local server_ip = ssh_conn:match("%S+%s+%S+%s+(%S+)")
        local user = vim.env.USER
        if not server_ip or not user then
          vim.notify("Cannot detect SSH connection info", vim.log.levels.ERROR)
          return
        end

        -- 解析目标路径
        local target = path
        if not target or target == "" then
          target = vim.fn.expand("%:p")
        else
          target = vim.fn.expand(target)
        end

        if target == "" then
          vim.notify("No file path", vim.log.levels.ERROR)
          return
        end

        -- 确保绝对路径
        if not vim.startswith(target, "/") then
          target = vim.fn.getcwd() .. "/" .. target
        end

        local cwd = vim.fn.getcwd()
        local project_name = vim.fn.fnamemodify(cwd, ":t")
        local local_path

        if vim.startswith(target, cwd .. "/") then
          local rel = target:sub(#cwd + 2)
          local_path = "~/Downloads/" .. project_name .. "/" .. rel
        else
          local_path = "~/Downloads/" .. target:sub(2)
        end

        local local_dir = vim.fn.fnamemodify(local_path, ":h")
        local cmd = string.format("mkdir -p %s && rsync -avz %s@%s:%s %s", local_dir, user, server_ip, target, local_path)
        vim.fn.setreg("+", cmd)
        vim.fn.setreg('"', cmd)
        vim.notify("Copied: " .. cmd, vim.log.levels.INFO)
      end

      vim.api.nvim_create_user_command("Rsync", function(opts)
        rsync_copy(opts.args)
      end, {
        nargs = "?",
        complete = "file",
        desc = "Generate rsync command and copy to clipboard",
      })
    end,
  },
}
