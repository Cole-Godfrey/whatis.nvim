-- both got a new name in neovim 0.13
local from_buf = vim.uri and vim.uri.from_buf or vim.uri_from_bufnr
local to_buf = vim.uri and vim.uri.to_buf or vim.uri_to_bufnr

-- columns are counted in utf-16 because most servers do, and neovim warns when they don't agree
local encoding = 'utf-16'

-- noice.nvim shows only the answer that comes last, and says "no information available" for every
-- server without one. this waits for all of them and hands it one answer
local function hover()
  local buf = vim.api.nvim_get_current_buf()
  vim.lsp.buf_request_all(buf, 'textDocument/hover', function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, function(replies)
    local contents = {}
    for _, reply in vim.spairs(replies) do
      local found = reply.result and reply.result.contents
      if found and table.concat(vim.lsp.util.convert_input_to_markdown_lines(found)):find('%S') then
        vim.list_extend(contents, contents[1] and { '---', found } or { found })
      end
    end
    require('noice.lsp.hover').on_hover(nil, contents[1] and { contents = contents } or nil, { bufnr = buf })
  end)
end

local function help_noice()
  local name = 'noice.lsp'
  local function patch(noice)
    if vim.lsp.buf.hover == noice.hover then
      vim.lsp.buf.hover = hover
    end
    noice.hover = hover
    return noice
  end
  if package.loaded[name] then
    patch(package.loaded[name])
  else -- it often gets loaded later
    package.preload[name] = function()
      package.preload[name], package.loaded[name] = nil, nil
      return patch(require(name))
    end
  end
end

-- a language server that runs inside neovim, so K shows what a value means next to what the
-- other servers say. stdio.lua is the one for other editors
---@param dispatchers vim.lsp.rpc.Dispatchers
---@return table client with the functions neovim needs to talk to a server
return function(dispatchers)
  local closed, id = false, 0
  help_noice()

  -- a comment that's wrong, or something in a neovim config that does nothing
  ---@param find whatis.Find|whatis.Idle
  local function diagnostic(buf, find)
    local line, row = vim.api.nvim_buf_get_lines(buf, find.row - 1, find.row, false)[1], find.row - 1
    local place, warning = find.lie or find, find.lie or find.fix
    return {
      range = {
        start = { line = row, character = vim.str_utfindex(line, encoding, place.s - 1, false) },
        ['end'] = { line = row, character = vim.str_utfindex(line, encoding, place.e, false) },
      },
      severity = vim.diagnostic.severity[warning and 'WARN' or 'HINT'],
      tags = not warning and { vim.lsp.protocol.DiagnosticTag.Unnecessary } or nil,
      source = 'whatis',
      message = find.lie and require('whatis.check').message(find.lie) or find.text,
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
      local function as_diagnostic(find) return diagnostic(buf, find) end
      local actions = require('whatis.check').actions(require('whatis').wrong(buf), params, as_diagnostic)
      local idle = require('whatis').idle(buf)
      return vim.list_extend(actions, #idle == 0 and {} or require('whatis.config').actions(
        idle, params, vim.api.nvim_buf_get_lines(buf, 0, -1, false), as_diagnostic,
        function(line) return vim.str_utfindex(line, encoding, #line, false) end
      ))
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

  -- warnings for comments that say something else than the value in front of them, and hints in a neovim config
  local function warn(uri)
    local buf = not closed and uri ~= 'file://' and to_buf(uri) -- that's a buffer without a name
    if not buf or not vim.api.nvim_buf_is_loaded(buf) then
      return
    end
    local finds = vim.list_extend(require('whatis').wrong(buf), require('whatis').idle(buf))
    local found = vim.tbl_map(function(find) return diagnostic(buf, find) end, finds)
    if #found > 0 or warned[uri] then
      warned[uri] = #found > 0 or nil
      dispatchers.notification('textDocument/publishDiagnostics', { uri = uri, diagnostics = found })
    end
  end

  return {
    request = function(method, params, callback, answered)
      id = id + 1
      local request = id
      vim.schedule(function()
        callback(nil, handlers[method] and handlers[method](params) or nil, request)
        if answered then
          answered(request)
        end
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
