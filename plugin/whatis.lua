if vim.g.loaded_whatis then
  return
end
vim.g.loaded_whatis = true

vim.api.nvim_create_user_command('Whatis', function(cmd)
  local whatis = require('whatis')
  if cmd.args == 'inline' then
    whatis.inline()
  elseif cmd.args ~= '' then
    whatis.peek({ text = cmd.args })
  else
    whatis.peek({ range = cmd.range == 2 })
  end
end, {
  nargs = '*',
  range = true,
  complete = function(arg)
    return vim.startswith('inline', arg) and { 'inline' } or {}
  end,
  desc = 'explain the value under the cursor',
})

vim.keymap.set({ 'n', 'x' }, '<Plug>(whatis)', function()
  require('whatis').peek()
end, { desc = 'explain the value under the cursor' })
