// what the pages that check a public repository have in common. github sends the files straight to the browser
import { Lua } from 'wasmoon-lua5.1'

export const make = (tag, ...children) => {
  const node = document.createElement(tag)
  node.append(...children)
  return node
}
export const count = (n, one) => `${n.toLocaleString('en')} ${one}${n === 1 ? '' : 's'}`

const start = async () => {
  const lua = await Lua.create({ customWasmUri: 'lua.wasm' })
  await lua.doString(await (await fetch('whatis.txt')).text())
  return lua.global
}
let engine
export const lua = () => (engine ??= start())

const encode = (path) => path.split('/').map(encodeURIComponent).join('/')
export const link = (repo, path, row) => `https://github.com/${repo}/blob/HEAD/${encode(path)}#L${row}`

// something went wrong, and the page says what
export class Say extends Error {}
export const why = (error) => (error instanceof Say ? error.message : "that didn't work. are you online?")

export const files = async (repo) => {
  const answer = await fetch(`https://api.github.com/repos/${repo}/git/trees/HEAD?recursive=1`)
  if (answer.status === 404) throw new Say(`there's no public repository called ${repo}.`)
  if (answer.status === 403 || answer.status === 429) throw new Say('github only lets you look at 60 repositories an hour like this. try again later.')
  if (!answer.ok) throw new Say(`github says there's nothing in ${repo}.`)
  return (await answer.json()).tree.filter((file) => file.type === 'blob' && file.size && file.size < 500_000).map((file) => file.path)
}

// gives each file to use(path, text), until that returns false
export const read = async (repo, paths, use) => {
  let next = 0, going = true
  const work = async () => {
    while (going && next < paths.length) {
      const path = paths[next++]
      const file = await fetch(`https://raw.githubusercontent.com/${repo}/HEAD/${encode(path)}`)
      if (file.status === 429) going = false
      if (!file.ok) continue
      const text = await file.text()
      if (going && use(path, text) === false) going = false
    }
  }
  await Promise.all(Array.from({ length: 60 }, work))
}
