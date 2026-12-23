-- both got a new name in neovim 0.13
local from_buf = vim.uri and vim.uri.from_buf or vim.uri_from_bufnr
local to_buf = vim.uri and vim.uri.to_buf or vim.uri_to_bufnr

-- a language server that only knows hover and runs inside neovim, so K shows what a value
-- means next to what the other servers say
---@param dispatchers vim.lsp.rpc.Dispatchers
---@return table client with the functions neovim needs to talk to a server
return function(dispatchers)
  local closed, id = false, 0
  local handlers = {
    initialize = function()
      return { capabilities = { hoverProvider = true, positionEncoding = 'utf-8' }, serverInfo = { name = 'whatis' } }
    end,
    ['textDocument/hover'] = function(params)
      local uri, row = params.textDocument.uri, params.position.line
      local buf = vim.api.nvim_get_current_buf()
      if from_buf(buf) ~= uri then -- buffers without a name can't be found by their uri
        buf = to_buf(uri)
      end
      local text, from, to = require('whatis').at(buf, row, params.position.character)
      return text and {
        contents = { kind = 'plaintext', value = text },
        range = { start = { line = row, character = from }, ['end'] = { line = row, character = to } },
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
