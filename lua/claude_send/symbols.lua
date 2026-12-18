-- Functions, methods and classes of a buffer: from its language server
-- (documentSymbol), else from the treesitter textobjects query
-- (@function.outer, @class.outer; nvim-treesitter-textobjects provides them).
local M = {}

---@class claude_send.Symbol
---@field name string
---@field kind string  "function" | "method" | "class" | "constructor" | "enum" | "interface" | "struct"
---@field l1 integer   first line (1-based)
---@field l2 integer   last line

-- LSP SymbolKind -> kind, for the kinds listed
local LSP_KINDS = {
  [5] = "class", [6] = "method", [9] = "constructor", [10] = "enum",
  [11] = "interface", [12] = "function", [23] = "struct",
}

---Last line (1-based) of a range ending at 0-based `line0`, `col`: a range
---ending at column 0 ends on the line before.
local function end_line(line0, col)
  return (col == 0 and line0 > 0) and line0 or line0 + 1
end

---@return claude_send.Symbol[]?
local function lsp_symbols(buf)
  if #vim.lsp.get_clients({ bufnr = buf, method = "textDocument/documentSymbol" }) == 0 then return nil end
  local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
  local responses = vim.lsp.buf_request_sync(buf, "textDocument/documentSymbol", params, 1500)
  for _, resp in pairs(responses or {}) do
    if type(resp.result) == "table" and #resp.result > 0 then
      local out = {}
      local function walk(symbols, parent)
        for _, s in ipairs(symbols) do
          local kind = LSP_KINDS[s.kind]
          local range = s.range or (s.location and s.location.range) -- DocumentSymbol | SymbolInformation
          local name = parent and (parent .. "." .. s.name) or s.name
          if kind and range and not s.name:match("^<.*>$") and not s.name:match("^anonymous") then
            out[#out + 1] = { name = name, kind = kind, l1 = range.start.line + 1,
              l2 = math.max(range.start.line + 1, end_line(range["end"].line, range["end"].character)) }
          end
          if s.children then walk(s.children, kind and name or parent) end
        end
      end
      walk(resp.result, nil)
      return out
    end
  end
end

---Name of an anonymous function `node`: what it's assigned to (`M.f = function`,
---`f: () =>`), or its first line when it starts one (decorated...); nil for a
---callback (an argument).
local function anonymous_name(buf, node)
  local r1, c1 = node:range()
  local first = vim.api.nvim_buf_get_lines(buf, r1, r1 + 1, false)[1] or ""
  local before = first:sub(1, c1)
  if vim.trim(before) == "" then return vim.trim(first) end
  return before:match("([%w_%.%[%]\"'$]+)%s*[=:]%s*$")
end

---@return claude_send.Symbol[]?
local function ts_symbols(buf)
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if not ok or not parser then return nil end
  local okq, query = pcall(vim.treesitter.query.get, parser:lang(), "textobjects")
  if not okq or not query then return nil end
  local root = parser:parse()[1]:root()
  local out, seen = {}, {}
  for id, node in query:iter_captures(root, buf) do
    local cap = query.captures[id]
    local kind = (cap == "function.outer" and "function") or (cap == "class.outer" and "class") or nil
    local r1, _, r2, c2 = node:range()
    local key = r1 .. ":" .. r2
    if kind and not seen[key] then
      seen[key] = true
      local name_node = node:field("name")[1]
      local name = name_node and vim.treesitter.get_node_text(name_node, buf) or anonymous_name(buf, node)
      if name and name ~= "" then
        out[#out + 1] = { name = name:gsub("%s+", " "):sub(1, 80), kind = kind,
          l1 = r1 + 1, l2 = math.max(r1 + 1, end_line(r2, c2)) }
      end
    end
  end
  return out
end

---Functions, methods and classes of `buf`, in file order (enclosing ones first).
---@return claude_send.Symbol[]
function M.get(buf)
  local out = lsp_symbols(buf)
  if not out or #out == 0 then out = ts_symbols(buf) or {} end
  table.sort(out, function(a, b) return a.l1 < b.l1 or (a.l1 == b.l1 and a.l2 > b.l2) end)
  return out
end

---The innermost of `symbols` around `line`, among `kinds` (a set) if given.
---@param symbols claude_send.Symbol[]
---@param kinds table<string, boolean>?
---@return claude_send.Symbol?
function M.at(symbols, line, kinds)
  local best
  for _, s in ipairs(symbols) do
    if s.l1 <= line and line <= s.l2 and (not kinds or kinds[s.kind])
      and (not best or s.l2 - s.l1 <= best.l2 - best.l1) then
      best = s
    end
  end
  return best
end

---A loaded buffer holding `file` (unlisted when it wasn't open), with its filetype set.
function M.file_buf(file)
  local buf = vim.fn.bufadd(file)
  if not vim.api.nvim_buf_is_loaded(buf) then
    vim.fn.bufload(buf)
    if vim.bo[buf].filetype == "" then
      vim.bo[buf].filetype = vim.filetype.match({ buf = buf, filename = file }) or ""
    end
  end
  return buf
end

return M
