// puts everything the extension needs into vscode/dist
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { build } from '../web/node_modules/esbuild/lib/main.js'
import { bundle } from '../web/bundle.js'

process.chdir(import.meta.dirname)
const modules = '../web/node_modules/wasmoon-lua5.1/'
await rm('dist', { recursive: true, force: true })
await mkdir('dist')
await writeFile('dist/whatis.lua', await bundle(/(cli|graph|look|server)\.lua$/) + await readFile('ask.lua', 'utf8'))
await copyFile(modules + 'dist/liblua5.1.wasm', 'dist/lua.wasm')
await copyFile('../LICENSE', 'LICENSE')

const options = {
  absWorkingDir: import.meta.dirname,
  entryPoints: ['extension.js'],
  bundle: true,
  minify: true,
  format: 'cjs',
  target: 'es2022',
  external: ['vscode'],
  alias: { lodash: '../web/lodash.js' },
  nodePaths: ['../web/node_modules'],
  banner: { js: `/*\nlua.wasm is lua 5.1, copyright (c) 1994-2012 lua.org, puc-rio, and comes with wasmoon-lua5.1. both have this license:\n\n${await readFile(modules + 'LICENSE', 'utf8')}*/` },
}
await build({ ...options, outfile: 'dist/node.js', platform: 'node' })
const nothing = {
  name: 'what browsers do not have',
  setup(build) {
    build.onResolve({ filter: /^(node:.*|module|fs|url|path)$/ }, ({ path }) => ({ path, namespace: 'nothing' }))
    build.onLoad({ filter: /.*/, namespace: 'nothing' }, () => ({ contents: '' }))
  },
}
await build({
  ...options,
  outfile: 'dist/web.js',
  platform: 'browser',
  plugins: [nothing],
  alias: { ...options.alias, 'wasmoon-lua5.1': `${modules}dist/index.mjs` },
  define: { 'import.meta.url': '"https://localhost/"' }, // where lua.wasm would be if it wasn't given
})
