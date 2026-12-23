local checker = require('whatis.check')
local server = require('whatis.stdio')

-- only used for labels, which are plain letters
vim.api.nvim_strwidth = string.len

local sent
function server.send(message)
  sent[#sent + 1] = message
end

-- hands a message to the language server and returns everything it sends back
function talk(message)
  sent = {}
  server.handle(vim.json.decode(message, { luanil = { object = true, array = true } }))
  return vim.json.encode(sent)
end

function wants(path)
  return checker.signs(path) ~= nil and not checker.is_skipped(path)
end
