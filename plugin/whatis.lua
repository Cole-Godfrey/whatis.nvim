if vim.g.loaded_whatis then
  return
end
vim.g.loaded_whatis = true

vim.api.nvim_create_user_command('Whatis', function(cmd)
  local whatis = require('whatis')
  if cmd.args == 'inline' then
    whatis.inline()
  elseif cmd.fargs[1] == 'check' then
    whatis.check(vim.tbl_map(vim.fn.expand, vim.list_slice(cmd.fargs, 2)))
  elseif cmd.fargs[1] == 'config' then
    whatis.config(cmd.fargs[2] and vim.fn.expand(cmd.fargs[2]))
  elseif cmd.args ~= '' then
    whatis.peek({ text = cmd.args })
  else
    whatis.peek({ range = cmd.range == 2 })
  end
end, {
  nargs = '*',
  range = true,
  complete = function(arg, line)
    if line:find('Whatis%s+check%s') or line:find('Whatis%s+config%s') then
      return vim.fn.getcompletion(arg, 'file')
    end
    return vim.tbl_filter(function(name)
      return vim.startswith(name, arg)
    end, { 'check', 'config', 'inline' })
  end,
  desc = 'explain the value under the cursor',
})

vim.keymap.set({ 'n', 'x' }, '<Plug>(whatis)', function()
  require('whatis').peek()
end, { desc = 'explain the value under the cursor' })
