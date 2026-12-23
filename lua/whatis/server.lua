-- both got a new name in neovim 0.13
local from_buf = vim.uri and vim.uri.from_buf or vim.uri_from_bufnr
local to_buf = vim.uri and vim.uri.to_buf or vim.uri_to_bufnr

-- columns are counted in utf-16 because most servers do, and neovim warns when they don't agree
local encoding = 'utf-16'

-- a language server that only knows hover and runs inside neovim, so K shows what a value
-- means next to what the other servers say. stdio.lua is the one for other editors
---@param dispatchers vim.lsp.rpc.Dispatchers
---@return table client with the functions neovim needs to talk to a server
return function(dispatchers)
  local closed, id = false, 0
  local handlers = {
    initialize = function()
      return { capabilities = { hoverProvider = true, positionEncoding = encoding }, serverInfo = { name = 'whatis' } }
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
  return {
    request = function(method, params, callback)
      id = id + 1
      local request = id
      vim.schedule(function()
        callback(nil, handlers[method] and handlers[method](params) or nil, request)
      end)
      return true, request
    end,
    notify = function(method)
      if method == 'exit' and not closed then
        closed = true
        dispatchers.on_exit(0, 0)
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
