-- both got a new name in neovim 0.13
local from_buf = vim.uri and vim.uri.from_buf or vim.uri_from_bufnr
local to_buf = vim.uri and vim.uri.to_buf or vim.uri_to_bufnr

-- columns are counted in utf-16 because most servers do, and neovim warns when they don't agree
local encoding = 'utf-16'

-- a language server that runs inside neovim, so K shows what a value means next to what the
-- other servers say. stdio.lua is the one for other editors
---@param dispatchers vim.lsp.rpc.Dispatchers
---@return table client with the functions neovim needs to talk to a server
return function(dispatchers)
  local closed, id = false, 0

  local function diagnostic(buf, find)
    local line, row = vim.api.nvim_buf_get_lines(buf, find.row - 1, find.row, false)[1], find.row - 1
    return {
      range = {
        start = { line = row, character = vim.str_utfindex(line, encoding, find.lie.s - 1, false) },
        ['end'] = { line = row, character = vim.str_utfindex(line, encoding, find.lie.e, false) },
      },
      severity = vim.diagnostic.severity.WARN,
      source = 'whatis',
      message = require('whatis.check').message(find.lie),
    }
  end

  local handlers = {
    initialize = function()
      return {
        capabilities = {
          hoverProvider = true, codeActionProvider = true, positionEncoding = encoding, textDocumentSync = { openClose = true, change = 2 },
        },
        serverInfo = { name = 'whatis' },
      }
    end,
    ['textDocument/codeAction'] = function(params)
      local buf = to_buf(params.textDocument.uri)
      return require('whatis.check').actions(require('whatis').wrong(buf), params, function(find) return diagnostic(buf, find) end)
    end,
    ['textDocument/hover'] = function(params)
      local uri, row = params.textDocument.uri, params.position.line
      local buf = vim.api.nvim_get_current_buf()
      if from_buf(buf) ~= uri then -- buffers without a name can't be found by their uri
        buf = to_buf(uri)
      end
      local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
      local text, from, to = require('whatis').at(buf, row, vim.str_byteindex(line, encoding, params.position.character, false))
      return text and {
        contents = { kind = 'plaintext', value = text },
        range = {
          start = { line = row, character = vim.str_utfindex(line, encoding, from, false) },
          ['end'] = { line = row, character = vim.str_utfindex(line, encoding, to, false) },
        },
      }
    end,
  }
  local warned = {} ---@type table<string, boolean>

  -- warnings for comments that say something else than the value in front of them
  local function warn(uri)
    local buf = not closed and uri ~= 'file://' and to_buf(uri) -- that's a buffer without a name
    if not buf or not vim.api.nvim_buf_is_loaded(buf) then
      return
    end
    local found = vim.tbl_map(function(find) return diagnostic(buf, find) end, require('whatis').wrong(buf))
    if #found > 0 or warned[uri] then
      warned[uri] = #found > 0 or nil
      dispatchers.notification('textDocument/publishDiagnostics', { uri = uri, diagnostics = found })
    end
  end

  return {
    request = function(method, params, callback)
      id = id + 1
      local request = id
      vim.schedule(function()
        callback(nil, handlers[method] and handlers[method](params) or nil, request)
      end)
      return true, request
    end,
    notify = function(method, params)
      if method == 'exit' and not closed then
        closed = true
        dispatchers.on_exit(0, 0)
      elseif method == 'textDocument/didOpen' or method == 'textDocument/didChange' then
        vim.schedule(function()
          warn(params.textDocument.uri)
        end)
      end
      return true
    end,
    is_closing = function()
      return closed
    end,
    terminate = function()
      closed = true
    end,
  }
end
