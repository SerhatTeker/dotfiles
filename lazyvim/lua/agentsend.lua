-- agentsend: send the current selection (or the whole file) to an agent's prompt
-- running in a herdr pane or a tmux pane.
--
-- Flow: pick a target, type an optional note, then the module types
--   path:start-end
--   ```<filetype>
--   <lines>
--   ```
--   <note>
-- into the target's prompt. send() moves you to the target to review and
-- submit; send({ submit = true }) presses Enter and keeps you in nvim.
--
-- The other way, agent to nvim, is vo (bin/vo): an agent opens a file in a new
-- tab or window. The two are separate flows: agentsend is nvim -> agent,
-- vo is agent -> nvim.

local M = {}

local STATE_ICONS = {
  working = "◐",
  blocked = "!",
  idle = "○",
}

local function notify(msg, level)
  vim.notify("agentsend: " .. msg, level or vim.log.levels.INFO)
end

-- Runs cmd and returns its stdout, or nil and an error message.
local function run(cmd)
  local ok, res = pcall(function()
    return vim.system(cmd, { text = true }):wait()
  end)
  if not ok then
    return nil, tostring(res)
  end
  if res.code ~= 0 then
    return nil, vim.trim(res.stderr or "")
  end
  return res.stdout
end

local function herdr_json(args)
  local out, err = run(vim.list_extend({ "herdr" }, args))
  if not out then
    return nil, err
  end
  local ok, decoded = pcall(vim.json.decode, out)
  if not ok or type(decoded) ~= "table" or type(decoded.result) ~= "table" then
    return nil, "unexpected output from herdr " .. table.concat(args, " ")
  end
  return decoded.result
end

-- Which multiplexer we run in: "herdr", "tmux", or nil.
function M.backend()
  if vim.env.HERDR_ENV and vim.env.HERDR_ENV ~= "" then
    return "herdr"
  end
  if vim.env.TMUX and vim.env.TMUX ~= "" then
    return "tmux"
  end
  return nil
end

-- Targets: { id = pane id, label = picker row }.
function M.herdr_targets()
  local agents, err = herdr_json({ "agent", "list" })
  if not agents then
    return nil, err
  end
  local labels = {}
  local workspaces = herdr_json({ "workspace", "list" })
  for _, ws in ipairs(workspaces and workspaces.workspaces or {}) do
    labels[ws.workspace_id] = ws.label
  end
  local targets = {}
  for _, a in ipairs(agents.agents or {}) do
    local state = a.agent_status or "unknown"
    table.insert(targets, {
      id = a.pane_id,
      label = string.format(
        "%s %s  %s  %s",
        STATE_ICONS[state] or "?",
        labels[a.workspace_id] or a.workspace_id or "",
        a.name or a.agent or a.pane_id,
        state
      ),
    })
  end
  return targets
end

function M.tmux_targets()
  local out, err = run({
    "tmux",
    "list-panes",
    "-a",
    "-F",
    "#{pane_id}\t#{session_name}:#{window_index}.#{pane_index}\t#{pane_current_command}\t#{pane_current_path}",
  })
  if not out then
    return nil, err
  end
  local targets = {}
  for line in out:gmatch("[^\n]+") do
    local id, where, cmd, path = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
    if id and id ~= vim.env.TMUX_PANE then
      table.insert(targets, { id = id, label = string.format("%s  %s  %s", where, cmd, path) })
    end
  end
  return targets
end

-- The text typed into the prompt.
function M.format(path, first, last, lines, filetype, note)
  local parts = { string.format("%s:%d-%d", path, first, last), "```" .. (filetype or "") }
  vim.list_extend(parts, lines)
  table.insert(parts, "```")
  if note and note ~= "" then
    table.insert(parts, note)
  end
  return table.concat(parts, "\n")
end

local function deliver(backend, target, text, submit)
  local steps
  if backend == "herdr" then
    steps = { { "herdr", "pane", "send-text", target.id, text } }
    if submit then
      table.insert(steps, { "herdr", "pane", "send-keys", target.id, "enter" })
    end
  else
    steps = { { "tmux", "send-keys", "-t", target.id, "-l", text } }
    if submit then
      table.insert(steps, { "tmux", "send-keys", "-t", target.id, "Enter" })
    end
  end
  for _, cmd in ipairs(steps) do
    local out, err = run(cmd)
    if not out then
      notify("sending failed: " .. err, vim.log.levels.ERROR)
      return false
    end
  end
  return true
end

local function focus(backend, target)
  if backend == "herdr" then
    local out, err = run({ "herdr", "agent", "focus", target.id })
    if not out then
      notify("could not focus the agent: " .. err, vim.log.levels.WARN)
    end
    return
  end
  run({ "tmux", "select-window", "-t", target.id })
  run({ "tmux", "select-pane", "-t", target.id })
  run({ "tmux", "switch-client", "-t", target.id })
end

-- Sends lines first..last of the current buffer (default: the whole file).
-- opts: { first = n, last = n, submit = bool }
function M.send(opts)
  opts = opts or {}
  local backend = M.backend()
  if not backend then
    notify("not inside herdr or tmux, nothing sent", vim.log.levels.WARN)
    return
  end

  local buf = vim.api.nvim_get_current_buf()
  local first = opts.first or 1
  local last = opts.last or vim.api.nvim_buf_line_count(buf)
  if first > last then
    first, last = last, first
  end
  local lines = vim.api.nvim_buf_get_lines(buf, first - 1, last, false)
  local name = vim.api.nvim_buf_get_name(buf)
  local path = name ~= "" and vim.fn.fnamemodify(name, ":p") or "[No Name]"
  local filetype = vim.bo[buf].filetype

  local targets, err
  if backend == "herdr" then
    targets, err = M.herdr_targets()
  else
    targets, err = M.tmux_targets()
  end
  if not targets then
    notify("could not list targets: " .. (err or ""), vim.log.levels.ERROR)
    return
  end
  if #targets == 0 then
    notify("no agents found", vim.log.levels.WARN)
    return
  end

  vim.ui.select(targets, {
    prompt = opts.submit and "Send and submit to" or "Send to",
    format_item = function(t)
      return t.label
    end,
  }, function(target)
    if not target then
      return
    end
    vim.ui.input({ prompt = "Note (optional): " }, function(note)
      if note == nil then
        return
      end
      local text = M.format(path, first, last, lines, filetype, note)
      if not deliver(backend, target, text, opts.submit) then
        return
      end
      if opts.submit then
        notify("sent to " .. target.label)
      else
        focus(backend, target)
      end
    end)
  end)
end

-- Keymap callback: visual mode sends the selected lines, normal mode the file.
local function from_mode(submit)
  return function()
    local mode = vim.fn.mode()
    if mode == "v" or mode == "V" or mode == "\22" then
      local first, last = vim.fn.line("v"), vim.fn.line(".")
      vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
      M.send({ first = math.min(first, last), last = math.max(first, last), submit = submit })
    else
      M.send({ submit = submit })
    end
  end
end

-- opts.keys: { send = lhs, submit = lhs }; set one to false to skip it.
function M.setup(opts)
  opts = opts or {}
  local keys = vim.tbl_extend("force", { send = "<leader>as", submit = "<leader>aS" }, opts.keys or {})
  if keys.send then
    vim.keymap.set({ "n", "x" }, keys.send, from_mode(false), { desc = "Send to agent (review there)" })
  end
  if keys.submit then
    vim.keymap.set({ "n", "x" }, keys.submit, from_mode(true), { desc = "Send to agent and submit" })
  end
end

return M
