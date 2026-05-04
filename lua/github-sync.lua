local M = {}

-- Helper to run system commands
local function exec(cmd, cwd)
  local co = coroutine.running()
  vim.system(cmd, { cwd = cwd, text = true }, function(obj)
    coroutine.resume(co, obj)
  end)
  return coroutine.yield()
end

function M.sync()

  local file = vim.api.nvim_buf_get_name(0)

  if file == "" then
    vim.schedule(function()
      vim.notify("Buffer has no file name.", vim.log.levels.WARN)
    end)
    return
  end

  local dir = vim.fn.fnamemodify(file, ":h")
  
  coroutine.wrap(function()
    
    -- 1. Check if dir is a git repository
    local check = exec({ "git", "rev-parse", "--is-inside-work-tree" }, dir)
    if check.code ~= 0 then
      vim.schedule(function()
        vim.notify("Not in a git repository.", vim.log.levels.WARN)
      end)
      return
    end

    -- 2. Verify 'origin' remote exists
    local remote_check = exec({ "git", "remote", "get-url", "origin" }, dir)
    if remote_check.code ~= 0 then
      vim.schedule(function() 
        vim.notify("Remote 'origin' not found. Please add one first.", vim.log.levels.WARN) 
      end)
      return
    end

    -- 3. Get current branch
    local branch_res = exec({ "git", "branch", "--show-current" }, dir)
    local current_branch = vim.trim(branch_res.stdout or "")
    if current_branch == "" then
      vim.schedule(function()
        notify("No active branch detected. Please checkout a branch or make an initial commit.", vim.log.levels.WARN)
      end)
      return
    end

    -- 4. Check status
    local status = exec({ "git", "status", "--porcelain" }, dir)
    local has_changes = status.stdout and status.stdout:gsub("%s+", "") ~= ""

    -- 5. If changes exist, Commit them
    if has_changes then
      -- Generate commit message
      -- Format: "hostname YYYY-M-D HH:MM:SS"
      local hostname = vim.uv.os_gethostname()
      local date_msg = os.date("%Y-%m-%d %H:%M:%S")
      local commit_msg = hostname .. " " .. date_msg
      -- Stage all changes
      exec({ "git", "add", "-A" }, dir)
      -- Commit changes
      local commit = exec({ "git", "commit", "-m", commit_msg }, dir)
      if commit.code ~= 0 then
        vim.schedule(function()
          vim.notify("Commit failed:\n" .. commit.stderr, vim.log.levels.ERROR)
        end)
        return
      end
    end

    -- 6. Pull with merge strategy to handle conflicts gracefully
    local pull = exec({ "git", "pull", "origin", current_branch, "--no-rebase" }, dir)
    
    if pull.code ~= 0 then
      vim.schedule(function()
        vim.notify("Pull failed! Check for merge conflicts.\n" .. pull.stderr, vim.log.levels.ERROR)
      end)
      return
    end

    -- 7. If changes exist, Push them
    if has_changes then
      local push = exec({ "git", "push", "-u", "origin", current_branch }, dir)
      vim.schedule(function()
        if push.code == 0 then
          vim.notify("Successfully synced!", vim.log.levels.INFO)
        else
          vim.notify("Push failed.\n" .. push.stderr, vim.log.levels.ERROR)
        end
      end)
    end

  end)()
end

function M.setup()
  vim.api.nvim_create_user_command("Sync", M.sync, {})
end

return M
