-- the language server for other editors, which talk to it over stdin and stdout
local whatis = require('whatis')

local files = {} ---@type table<string, { path: string, ft: string, lines: string[] }>
local encoding, markdown = 'utf-16', false

-- how many columns a letter counts for
local function columns(char)
  return encoding == 'utf-8' and #char or encoding == 'utf-16' and #char == 4 and 2 or 1
end

local function to_byte(line, column)
  local byte = 0
  for char in line:gmatch('[^\128-\191][\128-\191]*') do
    column = column - columns(char)
    if column < 0 then
      break
    end
    byte = byte + #char
  end
  return byte
end

local function to_column(line, byte)
  local column = 0
  for char in line:sub(1, byte):gmatch('[^\128-\191][\128-\191]*') do
    column = column + columns(char)
  end
  return column
end

local function text_of(list)
  if not markdown then
    return table.concat((whatis.render(list)), '\n')
  end
  return table.concat(vim.tbl_map(function(answer)
    local lines = vim.list_extend(whatis.render({ answer }), { '```' })
    lines[1] = '**' .. lines[1] .. '**\n```text'
    return (table.concat(lines, '\n'):gsub('\n  ', '\n'))
  end, list), '\n\n')
end

local function open(item)
  files[item.uri] = { path = item.uri, ft = item.languageId, lines = vim.split(item.text, '\r?\n') }
end

local handlers = {
  initialize = function(params)
    local general = params.capabilities.general or {}
    local hover = (params.capabilities.textDocument or {}).hover or {}
    if vim.list_contains(general.positionEncodings or {}, 'utf-8') then
      encoding = 'utf-8'
    end
    markdown = vim.list_contains(hover.contentFormat or {}, 'markdown')
    return {
      capabilities = { positionEncoding = encoding, textDocumentSync = 1, hoverProvider = true, inlayHintProvider = true },
      serverInfo = { name = 'whatis' },
    }
  end,
  ['textDocument/didOpen'] = function(params)
    open(params.textDocument)
  end,
  ['textDocument/didChange'] = function(params)
    local uri, changes = params.textDocument.uri, params.contentChanges
    open({ uri = uri, languageId = files[uri] and files[uri].ft, text = changes[#changes].text })
  end,
  ['textDocument/didClose'] = function(params)
    files[params.textDocument.uri] = nil
  end,
  ['textDocument/hover'] = function(params)
    local file, row = files[params.textDocument.uri], params.position.line
    local line = file and file.lines[row + 1] or ''
    local list, from, to = whatis.find(line, to_byte(line, params.position.character), file or {})
    return from and {
      contents = { kind = markdown and 'markdown' or 'plaintext', value = text_of(list) },
      range = {
        start = { line = row, character = to_column(line, from) },
        ['end'] = { line = row, character = to_column(line, to) },
      },
    }
  end,
  ['textDocument/inlayHint'] = function(params)
    local file, hints = files[params.textDocument.uri], {}
    for row = params.range.start.line, params.range['end'].line do
      local line = file and file.lines[row + 1]
      local notes = line and whatis.notes(line, file)
      if notes then
        hints[#hints + 1] = { position = { line = row, character = to_column(line, #line) }, label = notes, paddingLeft = true }
      end
    end
    return hints
  end,
}

local function read()
  local size
  for line in io.lines() do
    if line:find('^\r?$') then -- the message comes after an empty line
      return vim.json.decode(io.read(size), { luanil = { object = true, array = true } })
    end
    size = tonumber(line:match('^[Cc]ontent%-[Ll]ength: *(%d+)')) or size
  end
end

local function write(message)
  message.jsonrpc = '2.0'
  local text = vim.json.encode(message)
  io.write('Content-Length: ', #text, '\r\n\r\n', text)
  io.flush()
end

return function()
  for message in read do
    local handler = handlers[message.method]
    if message.method == 'exit' then
      return
    elseif message.id == nil or message.method == nil then
      if handler then
        handler(message.params)
      end
    elseif handler or message.method == 'shutdown' then
      local ok, result = pcall(handler or function() end, message.params)
      local failed = not ok and { code = -32603, message = tostring(result) } or nil
      write({ id = message.id, result = ok and (result or vim.NIL) or nil, error = failed })
    else
      write({ id = message.id, error = { code = -32601, message = message.method .. ' is not supported' } })
    end
  end
end
