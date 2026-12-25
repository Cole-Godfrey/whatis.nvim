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

// each example on the page gets an answer about the part that's marked in it
const ask = lua.global.get('ask')
const text = (html) => html.replace(/<[^>]*>/g, '').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&amp;/g, '&')
const wrong = [...(await read('index.html')).matchAll(/<button>(.*?<mark>(.*?)<\/mark>.*?)<\/button>/g)].filter(([, all, marked]) => {
  const { answers } = JSON.parse(ask(text(all)))
  return (answers[0]?.text ?? text(all)) !== text(marked)
})
for (const [, all] of wrong) console.log('FAIL example', text(all))

// a command can go on in the next line
const { answers } = JSON.parse(ask('docker run \\\n  --rm \\\n  alpine ls -l\n'))
const names = answers?.[0].rows.map(([name]) => name).join(' ')
const right = names === 'docker run --rm ls -l'
if (!right) console.log('FAIL docker run over three lines', names)

// several lines get a note each, and the page with apple's numbers says the same
const { lines } = JSON.parse(ask('Hardware Model: iPhone17,1\nTermination Reason: DYLD 1 Library missing\n'))
const report = lines.map(([, note]) => note).join() === 'iphone 16 pro,a library is missing' && (await read('site/apple.html')).includes('<td>DYLD 1</td><td>a library is missing</td>')
if (!report) console.log('FAIL crash report', lines)

// the same for windows
const { lines: event } = JSON.parse(ask('Event ID:      4625\nLogon Type:\t\t3\n\tSub Status:\t\t0xC0000064\n'))
const logon = event.map(([, note]) => note).join('\n') === "a logon failed, the status says why\nover the network, like for a shared folder\nthere's no user with that name"
  && (await read('site/windows.html')).includes("<td>0xc0000064 <small>-1073741724</small> <small>STATUS_NO_SUCH_USER</small></td><td>there's no user with that name</td>")
if (!logon) console.log('FAIL event of windows', event)

// and for programs
const { answers: [ended] } = JSON.parse(ask('rsync 23'))
const exits = await read('site/exits.html')
const exit = ended.short === "some files weren't copied, the errors above say which" && exits.includes(`<tr><td>23</td><td>${ended.short}</td></tr>`) && !/>nothing<|undefined|COUNT|OTHERS/.test(exits)
if (!exit) console.log('FAIL exit codes', ended)

// and for kubernetes
const { lines: status } = JSON.parse(ask('NAME    READY   STATUS             RESTARTS   AGE\napi-0   0/1     ImagePullBackOff   0          5m\n'))
const kube = await read('site/kubernetes.html')
const pod = status[1][1] === "the image can't be pulled, so kubernetes waits longer before each new try, up to 5 minutes" && kube.includes("<tr><td>ImagePullBackOff</td><td>the image can't be pulled, so")
  && kube.includes('<td>no node fits: not enough memory left. ') && !/undefined|COUNT|null</.test(kube)
if (!pod) console.log('FAIL status of a pod', status)

// a neovim config, with all files at once
const files = [
  { path: 'init.lua', text: "vim.opt.hlsearch = true\nvim.opt.number = true\nvim.cmd [[set formatoptions-=cro]] -- TODO: this doesn't seem to work\nvim.opt.wrap = true\n" },
  { path: 'lua/a.lua', text: 'vim.opt.wrap = false\n' },
]
const finds = JSON.parse(lua.global.get('idle')(JSON.stringify(files))).map(({ path, row, before, code, after, fix }) => [path, row, before + '|' + code + '|' + after, !!fix].join(' '))
const idle = finds.join('\n') === "init.lua 1 |vim.opt.hlsearch = true| false\ninit.lua 3 vim.cmd [[|set formatoptions-=cro|]] -- TODO: this doesn't seem to work true"
if (!idle) console.log('FAIL neovim config', finds)

process.exitCode = said.endsWith(' 0 failed') && !wrong.length && right && report && logon && exit && pod && idle ? 0 : 1
