// runs the plugin's own tests with the lua that the page uses, up to where they need an editor
import { readFile } from 'node:fs/promises'
import { Lua } from 'wasmoon-lua5.1'

const read = (file) => readFile(new URL(file, import.meta.url), 'utf8')
const [tests] = (await read('../tests/run.lua')).split('-- everything needs a title and rows')
const lua = await Lua.create()
await lua.doString(await read('site/whatis.txt'))
const said = await lua.doString(`
  vim.inspect = vim.json.encode
  local out = {}
  local io = { stdout = { write = function(_, ...)
    vim.list_extend(out, { ... })
  end } }
  ${tests.replace("vim.opt.rtp:prepend('.')", '')}
  return table.concat(out) .. passed .. ' passed, ' .. failed .. ' failed'
`)
console.log(said)
process.exitCode = said.endsWith(' 0 failed') ? 0 : 1
