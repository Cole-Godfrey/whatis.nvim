-- found by vim.lsp.enable('whatis')
return {
  cmd = function(dispatchers)
    return require('whatis.server')(dispatchers)
  end,
}
