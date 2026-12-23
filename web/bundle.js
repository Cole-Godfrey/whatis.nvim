// the plugin's own files in one, behind a stand-in for the parts of neovim they use
import { readFile, readdir } from 'node:fs/promises'

const read = (file) => readFile(new URL(file, import.meta.url), 'utf8')

export const bundle = async (unused) => {
  let code = await read('../cli/vim.lua')
  for (const file of (await readdir(new URL('../lua', import.meta.url), { recursive: true })).filter((f) => f.endsWith('.lua') && !unused.test(f)).sort()) {
    const name = file.replace(/([/\\]init)?\.lua$/, '').replace(/[/\\]/g, '.')
    code += `\npackage.preload['${name}'] = function(...)\n${await read('../lua/' + file.replaceAll('\\', '/'))}\nend\n`
  }
  return code
}
