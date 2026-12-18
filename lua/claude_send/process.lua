-- The process behind a terminal job, read from /proc: Linux only (nil elsewhere).
local M = {}

local function read_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end
M.read_file = read_file

---Environment, cwd, command name and first child of process `pid`.
local function info(pid)
  local data = read_file("/proc/" .. pid .. "/environ")
  if not data then return nil end
  local env = {}
  for kv in data:gmatch("[^%z]+") do
    local k, v = kv:match("^([^=]+)=(.*)$")
    if k then env[k] = v end
  end
  local children = read_file(("/proc/%d/task/%d/children"):format(pid, pid)) or ""
  return {
    pid = pid,
    env = env,
    cwd = vim.uv.fs_readlink("/proc/" .. pid .. "/cwd"),
    comm = vim.trim(read_file("/proc/" .. pid .. "/comm") or ""),
    child = tonumber(children:match("%d+")),
  }
end

local SHELLS = { sh = true, bash = true, dash = true, zsh = true, fish = true }

---The program run by terminal job `chan`: { pid, env, cwd, comm }, or nil.
---When a shell runs it (a wrapper script that execs it: `c2`...), its child is
---taken: a shell still has Neovim's environment and cwd.
function M.of_channel(chan)
  if not chan then return nil end
  local ok, pid = pcall(vim.fn.jobpid, chan)
  if not ok or not pid or pid <= 0 then return nil end
  local p = info(pid)
  for _ = 1, 3 do
    if not (p and SHELLS[p.comm] and p.child) then break end
    p = info(p.child) or p
  end
  return p
end

return M
