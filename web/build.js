// puts the whole site into web/site
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { build } from 'esbuild'
import { Lua } from 'wasmoon-lua5.1'
import { bundle } from './bundle.js'

process.chdir(import.meta.dirname)
await rm('site', { recursive: true, force: true })
await mkdir('site')
const read = (file) => readFile(file, 'utf8')

const code = await bundle(/(cli|ended|graph|look|server|stdio)\.lua$/) + await read('ask.lua')
await writeFile('site/whatis.txt', code)

await build({
  entryPoints: ['page.js', 'check.js', 'config.js'],
  outdir: 'site',
  bundle: true,
  minify: true,
  format: 'esm',
  target: 'es2022',
  external: ['module', 'fs', 'url', 'path', 'node:*'],
  alias: { lodash: './lodash.js' },
  banner: { js: `/*\nlua.wasm is lua 5.1, copyright (c) 1994-2012 lua.org, puc-rio, and comes with wasmoon-lua5.1. both have this license:\n\n${await read('node_modules/wasmoon-lua5.1/LICENSE')}*/` },
})
await copyFile('node_modules/wasmoon-lua5.1/dist/liblua5.1.wasm', 'site/lua.wasm')
for (const file of ['index.html', 'comments.html', 'years.html', 'monthly.html', 'config.html', 'page.css', 'list.js', 'icon.svg', 'card.png', 'comments.png', 'years.png', 'monthly.png', 'config.png', 'scaladex.png', 'indexnow.txt']) await copyFile(file, 'site/' + file)
await copyFile('../.github/demo.gif', 'site/neovim.gif')
await copyFile('../.github/tmux.gif', 'site/tmux.gif')
await copyFile('../.github/config.gif', 'site/config.gif')
await copyFile('../.github/kubectl.gif', 'site/kubectl.gif')

// the page with all well-known numbers, in the order and sections of the lists
const lua = await Lua.create()
await lua.doString(code)
await lua.doString(`
  -- json only has words as keys, so the numbers in a list with gaps turn into words
  function words(value)
    if type(value) ~= 'table' then
      return value
    end
    local n, gaps, new = 0, false, {}
    for _ in pairs(value) do
      n = n + 1
    end
    for i = 1, n do
      gaps = gaps or value[i] == nil
    end
    for key, inside in pairs(value) do
      new[gaps and tostring(key) or key] = words(inside)
    end
    return new
  end`)
const load = async (name) => JSON.parse(await lua.doString(`return vim.json.encode(words(require('whatis.${name}')))`))
const constants = await load('constants')
const decimals = await load('decimals')
const sections = new Map()
let title, count = 0
for (const line of (await read('../lua/whatis/constants.lua') + (await read('../lua/whatis/decimals.lua'))).split('\n')) {
  title = line.match(/^ {2}-- (.+)/)?.[1] ?? title
  const key = line.match(/^ {2}\['(.+?)'\] =/)?.[1]
  const row = key ? [key, constants[key]] : /^ {2}\{/.test(line) && Object.values(decimals.shift())
  if (key) delete constants[key]
  if (row) sections.set(title, [...(sections.get(title) ?? []), [row[0].split(' '), row[1]]])
}
if (decimals.length || Object.keys(constants).length) throw new Error('some rows are missing')
for (const [words, , numbers] of await load('tables')) {
  const text = words.replace('number %d that', 'what').replace('number %d in ', '').replace('%d', words.includes('sine') ? '1, 2, 3 and so on' : '2, 3, 5 and so on')
  sections.get('cryptography').push([numbers.match(/\w+/g).map((n) => '0x' + n), text])
}
const escape = (text) => text.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt()};`)
const number = (n) => `<span id="${n}">${n}</span>${n.startsWith('0x') ? ` <small>${BigInt(n)}</small>` : ''}`
const cell = (numbers) => {
  count += numbers.length
  const shown = numbers.length > 40 ? numbers.slice(0, 4) : numbers
  const more = numbers.length - shown.length
  return shown.map(number).join(shown[0].startsWith('0x') ? '<br>' : ' ') + (more ? `<br><small>and ${more} more</small>` : '')
}
const id = (text) => text.replaceAll(' ', '-')
const tables = [...sections].map(([name, rows]) => `<h2 id="${id(name)}">${name}</h2>
<table>
${rows.map(([numbers, words]) => `<tr${numbers.length > 40 ? ` data-more="${numbers.join(' ')}"` : ''}><td>${cell(numbers)}</td><td>${escape(words)}</td></tr>`).join('\n')}
</table>`).join('\n')
const links = [...sections.keys()].map((name) => `<a href="#${id(name)}">${name}</a>`).join('\n')
const list = await read('numbers.html')
await writeFile('site/numbers.html', list.replaceAll('COUNT', count).replace('LINKS', () => links).replace('TABLES', () => tables))
console.log(count, 'numbers in', sections.size, 'sections')

// apple's error numbers, crash codes and device names
const [errors, codes, devices] = [await load('errors'), await load('codes'), await load('devices')]
const byNumber = (list) => (Array.isArray(list) ? list.map((entry, i) => [i + 1, entry]) : Object.entries(list)).sort(([a], [b]) => Math.abs(a) - Math.abs(b)) // lua counts from 1
const named = (list, show = (n) => n) => byNumber(list).map(([n, entry]) => [show(n), ...entry.match(/^(\S+) (.*)$/s).slice(1)])
const hex = (n) => '0x' + Number(n).toString(16)
const signed = (n) => `${hex(n)} <small>${n - 2 ** 32}</small>`
const means = Object.fromEntries(Object.values(codes.signals))
const reports = Object.entries(errors.crash)
const apple = new Map([
  ['exceptions in crash reports', reports.map(([name, text]) => [name, '', text])],
  ['codes ios gives when it ends an app', Object.entries(await load('constants')).filter(([, text]) => /\bios (stopped|wrote)/.test(text)).map(([n, text]) => [n, '', text])],
  ['termination reasons', Object.entries(codes.reasons).flatMap(([who, list]) => byNumber(list).map(([n, text]) => [`${who.toUpperCase()} ${n}`, '', text]))],
  ['signals on macs and iphones', codes.mac_signals.map((name, i) => [i + 1, name.toUpperCase(), means[name]])],
  ['network errors, NSURLErrorDomain', named(errors.nsurl)],
  ['files, json and core data, NSCocoaErrorDomain', named(errors.cocoa)],
  ['macos errors, OSStatus', named(errors.macos)],
  ['purchases, SKErrorDomain', named(errors.domains.skerrordomain)],
  ['sign in with apple, AuthorizationError', named(errors.domains['com.apple.authenticationservices.authorizationerror'])],
  ['face id and touch id, LocalAuthentication', named(errors.domains['com.apple.localauthentication'])],
  ['location, kCLErrorDomain', named(errors.domains.kclerrordomain)],
  ['icloud, CKErrorDomain', named(errors.domains.ckerrordomain)],
  ['web views, WebKitErrorDomain', named(errors.domains.webkiterrordomain)],
  ['usb and drivers, IOReturn', named(errors.iokit, signed)],
  ['installing an app on a device', byNumber(errors.install).map(([n, text]) => [signed(n), '', text])],
  ['device names', Object.entries(devices).map(([text, names]) => [names.split(' ').join('<br>'), '', text])],
])
const codePage = async (file, sections, others = 0) => {
  const count = [...sections.values()].flat().filter(([first]) => first !== 'others').reduce((sum, [first]) => sum + String(first).split('<br>').length, 0)
  await writeFile(`site/${file}`, (await read(file)).replaceAll('COUNT', count.toLocaleString('en')).replace('OTHERS', others)
    .replace('LINKS', () => [...sections.keys()].map((name) => `<a href="#${id(name)}">${name}</a>`).join('\n'))
    .replace('TABLES', () => [...sections].map(([name, rows]) => `<h2 id="${id(name)}">${name}</h2>
<table>
${rows.map(([first, second, text]) => `<tr><td>${first}${second && second !== '-' ? ` <small>${second}</small>` : ''}</td><td>${escape(text)}</td></tr>`).join('\n')}
</table>`).join('\n')))
  console.log(count, 'codes on', file)
}
await codePage('apple.html', apple)

// and the ones that windows writes into its logs. each line of the lists is a number, sometimes a name, and what it means
const windows = await load('windows')
const lines = (list) => list.trimEnd().split('\n').map((line) => line.match(/^(\S+) (.*)$/).slice(1))
const plain = (topic, show = (key) => key) => lines(windows[topic]).map(([key, text]) => [show(key), '', text])
const withName = (topic, show = (key) => key) => lines(windows[topic]).map(([key, rest]) => [show(key), ...rest.match(/^(\S+) (.*)$/).slice(1)])
const zerox = (key) => '0x' + key
const long = (key) => parseInt(key, 16) < 2 ** 31 ? zerox(key) : `0x${key} <small>${parseInt(key, 16) - 2 ** 32}</small>`
const mixed = (key) => `${key} <small>${hex(key)}</small>`
const results = withName('hresult', long)
const starting = (pattern) => results.filter(([first]) => pattern.test(first))
const topics = { winget: /^0x8a15/, net: /^0x8013/, wsl: /^0x(800403|8037)/, wmi: /^0x80041/, database: /^0x80040e/ }
const [exits, lastErrors] = [[], []]
for (const [n, name, text] of named(errors.windows)) (n > 1600 && n < 1655 || n == 3010 || n == 3011 ? exits : lastErrors).push([n < 65536 ? `${n} <small>0x8007${Number(n).toString(16).padStart(4, 0)}</small>` : n, name, text])
const copied = JSON.parse(await lua.doString(`local out = {}
  for i, n in ipairs({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 16 }) do out[i] = { n, require('whatis').explain('robocopy exit code ' .. n)[1].short } end
  return vim.json.encode(out)`))
await codePage('windows.html', new Map([
  ['crash codes, NTSTATUS', withName('status', long)],
  ['blue screens', withName('bugs', (key) => '0x' + key.toUpperCase().padStart(8, 0))],
  ['errors, HRESULT', results.filter(([first]) => !Object.values(topics).some((pattern) => pattern.test(first)))],
  ['windows update and dism', withName('update', long)],
  ['upgrades, 0xC1900101 - 0x20017', [...plain('phases', (key) => `0x${key}____`), ...plain('steps', (key) => `0x___${key}`)]],
  ['activating windows', withName('activation', long)],
  ['exit codes of installers, msiexec', exits],
  ['messages of installers, Error 1722', plain('messages')],
  ['exit codes of robocopy', copied.map(([n, text]) => [n, '', text])],
  ['winget', starting(topics.winget)],
  ['wsl and virtual machines', starting(topics.wsl)],
  ['.net', starting(topics.net)],
  ['wmi', starting(topics.wmi)],
  ['databases', starting(topics.database)],
  ['scheduled tasks', withName('task', (key) => mixed(parseInt(key, 16)))],
  ['device manager, Code 43', plain('device')],
  ['websites in iis, HTTP Error 500.19', plain('iis')],
  ['errors by number, GetLastError', lastErrors],
  ['events in the security log', plain('events')],
  ['events in the other logs', plain('system')],
  ['events of sysmon', plain('sysmon')],
  ['logon types', withName('logon')],
  ['why a logon failed, %%2313', withName('reasons', (key) => '%%' + key)],
  ['kerberos errors', withName('kerberos', zerox)],
  ['encryption of kerberos tickets', plain('encryption', zerox)],
  ['userAccountControl', withName('account', mixed)],
  ['uac value in the security log', plain('audit', (key) => hex(key))],
  ['sAMAccountType', plain('kinds')],
  ['privileges', plain('rights')],
  ['access masks of files', plain('files', zerox)],
  ['access masks of programs, GrantedAccess', plain('processes', zerox)],
  ['letters of icacls', plain('icacls', (key) => `(${key})`)],
  ['letters of sddl, kinds of rules', plain('sddl_types')],
  ['letters of sddl, files and the registry', plain('sddl_rights')],
  ['letters of sddl, services', plain('sddl_service')],
  ['letters of sddl, active directory', plain('sddl_directory')],
  ['letters of sddl, users', plain('sddl_users')],
  ['well-known users and groups, SID', [
    ...Object.entries(codes.sids), ...byNumber(codes.windows_groups).map(([n, text]) => ['S-1-5-32-' + n, text]), ...byNumber(codes.windows_users).map(([n, text]) => ['S-1-5-21-…-' + n, text]),
  ].map(([sid, text]) => [sid, '', text])],
  ['registry', [...lines(windows.roots).map(([key, rest]) => [key, ...rest.match(/^(\S+) (.*)$/).slice(1)]), ...plain('values')]],
  ['when a service starts, Start in the registry', plain('start')],
]))

// what programs end with. first what's the same nearly everywhere, then program by program
const ask = async (list) => JSON.parse(await lua.doString(`local exits, out = require('whatis.exits'), {}
  for i, one in ipairs({ ${list.map(([name, n]) => `{ ${name ? `'${name}'` : 'false'}, ${n} }`).join(', ')} }) do
    out[i] = one[1] and exits.meaning(one[1], one[2]) or not one[1] and (exits.common(one[2])) or 'nothing'
  end
  return vim.json.encode(out)`))
const answers = async (name, numbers, show = (n) => n) => (await ask(numbers.map((n) => [name, n]))).map((text, i) => [show(numbers[i]), '', text])
const range = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => from + i)
const programs = (await read('../lua/whatis/exits.lua')).match(/M\.programs = \[\[\n(.*?)\]\]/s)[1].trimEnd().split('\n\n').map((block) => {
  const [names, ...rows] = block.split('\n')
  return [names.replace(' +', '').split(', ').map((name) => name.replace(/^~|\?$/g, '')), rows.map((row) => row.match(/^(\S+) (.*)$/).slice(1)), names.endsWith(' +')]
})
const exitPage = new Map([
  ['nearly everywhere', await answers('', [0, 1, 2, 101, 124, 125, 126, 127, 128, 255])],
  ['ended by a signal, which is 128 and its number', await answers('', [...range(129, 143), 146, 148, 152, 153, 159])],
  ['from sysexits.h, for programs that use it', await answers('', range(64, 78))],
  ['on windows', [...await answers('', [9009, 4294967295, 4294901760]), ...(await lua.doString(`local out = {}
    for i, n in ipairs({ 3221225477, 3221225725, 3221225781, 3221225786, 3221226505, 3762504530 }) do out[i] = { n, require('whatis').explain('exited with code ' .. n)[1].short } end
    return vim.json.encode(out)`).then(JSON.parse)).map(([n, text]) => [n, hex(n), text])]],
])
for (const [names, rows, sum] of programs.sort(([[a]], [[b]]) => a < b ? -1 : 1)) {
  const list = names[0] === 'curl' ? byNumber(errors.curl).map(([n, text]) => [n, '', text])
    : rows.map(([n, text]) => [n, '', text])
  if (names[0] === 'ffmpeg') {
    const windows = (n) => `${n} <small>${2 ** 32 - 256 + n} on windows</small>`
    list.push(['8', '', (await ask([['ffmpeg', 8]]))[0]], ...await answers('ffmpeg', [183]), ...await answers('ffmpeg', [218, 228, 234, 243, 244, 251, 254], windows))
  }
  list.sort(([a], [b]) => parseInt(a) - parseInt(b))
  if (sum) list.push(['others', '', 'these numbers added up, so 5 means 1 and 4'])
  exitPage.set(names.join(', '), list)
}
await codePage('exits.html', exitPage, programs.length - 5) // the title names five of them

// what kubernetes says. in the lists, # starts a new topic, and what helps next is behind a |
const kube = await load('kubernetes')
const [names, kinds] = [new Map(), new Map()]
for (const line of [kube.status, kube.calm, kube.trouble, kube.fine].join('').trimEnd().split('\n')) {
  const [, first, text] = line.match(/^(\S+) (.*)$/)
  if (first === '#') kinds.set(text, [])
  else if (!kinds.size) names.set(first.replace('?', ''), text)
  else {
    kinds.get([...kinds.keys()].at(-1)).push([first.replace('?', ''), '', text.replace(' | ', '. ')])
    names.set(first.replace('?', ''), text)
  }
}
// what the plugin says about a whole line
const about = async (list) => JSON.parse(await lua.doString(`local out = {}
  for i, line in ipairs({ ${list.map((line) => `[==[${line}]==]`).join(', ')} }) do
    for _, answer in ipairs(require('whatis').explain(line, nil, { path = '', ft = 'kubectl' })) do
      if answer.title == 'kubernetes' and answer.short and not out[i] then
        out[i] = answer.short
        for _, row in ipairs(answer.rows) do
          out[i] = row[1] == 'more' and out[i] .. '. ' .. row[2] or out[i]
        end
      end
    end
    out[i] = out[i] or error('no answer to ' .. line)
  end
  return vim.json.encode(out)`))
const messages = async (list) => (await about(list)).map((text, i) => [escape(list[i]), '', text])
const column = async (list) => (await about(list.map((status) => `api-0   0/1   ${status}   0   5m`))).map((text, i) => [list[i], '', text])
const shown = 'CrashLoopBackOff ImagePullBackOff ErrImagePull Error OOMKilled CreateContainerConfigError CreateContainerError RunContainerError StartError ContainerCreating PodInitializing Pending Terminating Evicted Completed Unknown NotReady ContainerStatusUnknown InvalidImageName ErrImageNeverPull UnexpectedAdmissionError OutOfcpu OutOfmemory NodeAffinity SchedulingGated'.split(' ')
const [pull, sandbox, provision] = ['Failed to pull image "registry.example.com/shop/api:2.4": ', 'Failed to create pod sandbox: ', 'failed to provision volume with StorageClass "fast": ']
const typical = {
  'finding a node': [
    '0/3 nodes are available: 3 Insufficient memory.', '0/3 nodes are available: 1 node(s) had untolerated taint {node-role.kubernetes.io/control-plane: }, 2 Insufficient cpu.',
    "0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector.", "0/3 nodes are available: 3 node(s) didn't match pod anti-affinity rules.", "0/3 nodes are available: 3 node(s) didn't match pod topology spread constraints.",
    '0/3 nodes are available: 3 Too many pods.', "0/3 nodes are available: 3 node(s) didn't have free ports for the requested pod ports.", '0/3 nodes are available: 3 node(s) were unschedulable.',
    '0/3 nodes are available: 3 node(s) had volume node affinity conflict.', '0/3 nodes are available: 3 node(s) exceed max volume count.', '0/3 nodes are available: pod has unbound immediate PersistentVolumeClaims.',
  ],
  images: [
    'Back-off pulling image "nginx:lates"', pull + 'not found', pull + 'manifest unknown', pull + 'pull access denied, repository does not exist or may require authorization', pull + '401 Unauthorized', pull + 'no basic auth credentials',
    pull + 'toomanyrequests: You have reached your pull rate limit', pull + 'dial tcp: lookup registry.example.com: no such host', pull + 'dial tcp 10.0.0.5:443: i/o timeout', pull + 'x509: certificate signed by unknown authority',
    pull + 'http: server gave HTTP response to HTTPS client', pull + 'no match for platform in manifest', pull + 'no space left on device',
  ],
  'pods and their containers': [
    'Back-off restarting failed container api in pod api-0', 'failed to create containerd task: exec: "server": executable file not found in $PATH', 'failed to create containerd task: exec: "/app/server": permission denied',
    'failed to create containerd task: exec: "/app/server": stat /app/server: no such file or directory', 'failed to create containerd task: error mounting "/etc/app.conf": not a directory', 'container has runAsNonRoot and image will run as root',
    'Readiness probe failed: HTTP probe failed with statuscode: 503', 'Readiness probe failed: HTTP probe failed with statuscode: 404', 'Readiness probe failed: dial tcp 10.244.0.9:8080: connect: connection refused',
    'Liveness probe failed: context deadline exceeded (Client.Timeout exceeded while awaiting headers)', 'Startup probe failed: dial tcp 10.244.0.9:8080: connect: connection refused', 'System OOM encountered, victim process: java, pid: 4711',
    'The node was low on resource: memory.', 'The node was low on resource: ephemeral-storage.', 'The node had condition: [DiskPressure].',
  ],
  'volumes and claims': [
    'MountVolume.SetUp failed for volume "tls" : secret "shop-tls" not found', 'MountVolume.SetUp failed for volume "conf" : configmap "shop" not found', 'MountVolume.SetUp failed for volume "conf" : object "shop"/"conf" not registered',
    'MountVolume.SetUp failed for volume "conf" : configmap references non-existent config key: app.yaml', 'MountVolume.MountDevice failed for volume "data" : driver name ebs.csi.aws.com not found in the list of registered CSI drivers',
    'Unable to attach or mount volumes: unmounted volumes=[data]: timed out waiting for the condition', `Multi-Attach error for volume "data" Volume is already exclusively attached to one node and can't be attached to another`,
    'storageclass.storage.k8s.io "fast" not found', provision + 'Unsupported access mode: MULTI_NODE_MULTI_WRITER', 'NodePath only supports ReadWriteOnce and ReadWriteOncePod (1.22+) access modes',
    provision + 'claim.Spec.Selector is not supported', provision + 'no topology key found on CSINode node-1', provision + 'an operation with the given Volume ID pvc-0b1d already exists', provision + 'code = ResourceExhausted',
    provision + 'code = DeadlineExceeded', provision + 'code = Unauthenticated', provision + 'create process timeout after 120 seconds',
  ],
  'the network and services': [
    sandbox + 'no IP addresses available in range set: 10.244.1.1-10.244.1.254', sandbox + 'failed to find plugin "calico" in path [/opt/cni/bin]', sandbox + 'open /run/flannel/subnet.env: no such file or directory',
    sandbox + 'stat /var/lib/calico/nodename: no such file or directory', sandbox + 'unable to connect to Cilium daemon: Cilium API client timeout exceeded', sandbox + 'context deadline exceeded', 'no endpoints available for service "webhook"',
  ],
  'deployments and autoscalers': [
    'Error creating: pods "api-0" is forbidden: exceeded quota: compute', 'Error creating: pods "api-0" is forbidden: violates PodSecurity "restricted:latest"', 'Error creating: Internal error occurred: failed calling webhook "validate.kyverno.svc"',
    'Error creating: pods "api-0" is forbidden: unable to validate against any security context constraint', 'Error creating: pods "api-0" is forbidden: error looking up service account shop/api: serviceaccount "api" not found',
  ],
}
for (const [title, list] of kinds) kinds.set(title, [...await messages(typical[title] ?? []), ...list.filter(([name]) => !shown.includes(name))])
kinds.get('volumes and claims').push(...lines(kube.volumes).map(([name, text]) => [name, '', text.replace(' | ', '. ')]))
const [fine, settings] = ['events and conditions that are fine', 'settings'].map((title) => [title, kinds.get(title)])
kinds.delete(fine[0])
kinds.delete(settings[0])
const kubePage = new Map([
  ['the status of a pod', [...shown.map((name) => [name, '', names.get(name).replace(' | ', '. ')]), ...await column(['Init:0/2', 'Init:Error', 'Init:CrashLoopBackOff', 'ExitCode:1', 'Signal:9'])]],
  ...kinds,
  ['errors of kubectl', await messages([
    'The connection to the server localhost:8080 was refused - did you specify the right host or port?', 'The connection to the server 10.0.0.5:6443 was refused - did you specify the right host or port?', 'Unable to connect to the server: dial tcp 10.0.0.5:6443: i/o timeout',
    'Unable to connect to the server: dial tcp: lookup k8s.example.com: no such host', 'Unable to connect to the server: x509: certificate signed by unknown authority', 'Unable to connect to the server: x509: certificate has expired or is not yet valid',
    'error: You must be logged in to the server (Unauthorized)', 'invalid apiVersion "client.authentication.k8s.io/v1alpha1"', `error: the server doesn't have a resource type "certificate"`, 'Error from server (NotFound): namespaces "shop" not found',
    'Error from server (NotFound): pods "api-0" not found', 'No resources found in default namespace.', 'container "api" in pod "api-0" is waiting to start: trying and failing to pull image', 'container "api" in pod "api-0" is waiting to start: PodInitializing',
    'previous terminated container "api" in pod "api-0" not found', 'error: Metrics API not available', 'no matches for kind "Ingress" in version "extensions/v1beta1"', 'The Deployment "api" is invalid: spec.selector: field is immutable',
    'the object has been modified; please apply your changes to the latest version and try again', 'timed out waiting for the condition',
    'error loading config file "/etc/rancher/k3s/k3s.yaml": open /etc/rancher/k3s/k3s.yaml: permission denied', 'error: context "prod" does not exist', 'error: current-context is not set',
    'Unable to connect to the server: getting credentials: exec: executable aws not found', 'Unable to connect to the server: dial tcp 127.0.0.1:6443: connect: connection refused', 'WARNING: Kubernetes configuration file is group-readable.',
    'Error from server: error dialing backend: dial tcp 10.0.0.4:10250: i/o timeout', 'error: unable to upgrade connection: container not found ("api")', 'error: unable to forward port because pod is not running. Current status=Pending', 'error: lost connection to pod',
    'error: deployment "web" exceeded its progress deadline', 'Error from server (AlreadyExists): namespaces "shop" already exists', 'Error from server (ServiceUnavailable): the server is currently unable to handle the request',
    'pods "web" is forbidden: exceeded quota: compute, requested: limits.cpu=2', 'pods "web" is forbidden: failed quota: compute: must specify limits.cpu for: web', 'pods "web" is forbidden: violates PodSecurity "restricted:latest"',
    'unable to create new content in namespace shop because it is being terminated', 'metadata.annotations: Too long: may not be more than 262144 bytes', 'Apply failed with 1 conflict: conflict with "helm" using apps/v1: .spec.replicas',
    'strict decoding error: unknown field "spec.template.spec.container"', 'unknown object type "nil" in Deployment.metadata', 'error converting YAML to JSON: yaml: line 5: mapping values are not allowed in this context',
    'error converting YAML to JSON: yaml: line 5: did not find expected key', 'error converting YAML to JSON: yaml: line 5: found character that cannot start any token',
    'failed calling webhook "webhook.cert-manager.io": no endpoints available for service "cert-manager-webhook"', 'failed calling webhook "webhook.cert-manager.io": context deadline exceeded', 'failed calling webhook "webhook.cert-manager.io": x509: certificate signed by unknown authority',
    'failed calling webhook "webhook.cert-manager.io": unable to load root certificates: unable to parse bytes as PEM block',
  ])],
  ['errors of helm', await messages([
    'Error: INSTALLATION FAILED: Kubernetes cluster unreachable: Get "http://localhost:8080/version": dial tcp [::1]:8080: connect: connection refused', 'another operation (install/upgrade/rollback) is in progress', 'chart "grafanaa" matching  not found in grafana index.', 'Error: INSTALLATION FAILED: cannot re-use a name that is still in use', 'Error: UPGRADE FAILED: "web" has no deployed releases',
    'Error: uninstall: Release not loaded: web: release: not found', 'Error: INSTALLATION FAILED: context deadline exceeded', 'Error: UPGRADE FAILED: pre-upgrade hooks failed: 1 error occurred: * timed out waiting for the condition',
    'Error: INSTALLATION FAILED: failed post-install: 1 error occurred', 'Error: INSTALLATION FAILED: resource Deployment/shop/web not ready. status: InProgress', 'ConfigMap "web" in namespace "shop" exists and cannot be imported into the current release: invalid ownership metadata',
    'executing "web/templates/deployment.yaml" at <.Values.image.tag>: nil pointer evaluating interface {}.tag',
  ])],
  ['errors of etcd', await messages([
    'etcdserver: request timed out', 'etcdserver: leader changed', 'etcdserver: no leader', 'etcdserver: mvcc: database space exceeded', 'etcdserver: request is too large',
  ])],
  ['the last words in a log', await messages([
    'exec /app/start.sh: no such file or directory', 'exec /app/server: exec format error', 'sh: 1: node: not found', 'Error: connect ECONNREFUSED 127.0.0.1:5432', 'Error: connect ECONNREFUSED 10.96.0.12:5432', 'getaddrinfo ENOTFOUND postgres', 'getaddrinfo EAI_AGAIN postgres',
    'dial tcp 10.96.0.12:5432: i/o timeout', 'listen EADDRINUSE: address already in use :::3000', 'bind() to 0.0.0.0:80 failed (13: Permission denied)', 'open /data/app.db: permission denied', 'open /tmp/cache: read-only file system', 'write /data/log: no space left on device',
    'password authentication failed for user "postgres"', 'x509: certificate signed by unknown authority', 'FATAL ERROR: JavaScript heap out of memory', 'java.lang.OutOfMemoryError: Java heap space', 'User "system:serviceaccount:shop:api" cannot list resource "pods"',
  ])],
  fine,
  ['settings', [
    ...settings[1].map(([name, , text]) => [name, Object.entries(kube.modes).find(([, long]) => long === name)?.[0], text]),
    ...kube.settings.trimEnd().split('\n').map((line) => line.match(/^(\S+) (\S+) (.*)$/).slice(1)).map(([key, word, text]) => [`${key}: ${word}`, '', text]),
  ]],
  ['labels, annotations and taints', lines(kube.labels).map(([name, text]) => [name, '', text])],
  ['old versions of the api', [
    ...lines(kube.gone).map(([name, text]) => [name, '', text.replace(/^(\S+) /, 'gone since kubernetes $1. ')]),
    ...lines(kube.moved).map(([name, text]) => [name, '', text.replace(/^(\S+) (.*)$/, `$2 ${text.includes(' and ') ? 'are' : 'is'} in ${name.replace('v1beta1', 'v1')} since kubernetes $1`)]),
  ]],
])
await codePage('kubernetes.html', kubePage)

// vim's options, with the letters and words that each one can have
const options = []
for (const line of (await read('../lua/whatis/options.lua')).match(/\[=\[\n(.*?)\]=\]/s)[1].trimEnd().split('\n')) {
  const [, word, meaning] = line.match(/^  (\S+) (.*)$/) ?? []
  const [, name, short, sort, text] = line.match(/^(\w+) ?(\w*) (:|=\w*) ?(.*)$/) ?? []
  if (word) options.at(-1).words.push([word, meaning])
  else options.push({ name, short, sort, text, words: [] })
}
// # is where the value goes, and #{...} what to say without one
const say = (text) => escape(text.replace(/##/g, '\0').replace(/#\{(.*?)\}/g, '$1').replace('#in', 'n spaces in').replace('#out', 'n spaces back').replace(/#(?![a-z])/g, 'n').replace(/\0/g, '#'))
const word = (text, meaning, option) => text === '""' ? 'empty' : /flags|cino/.test(option.sort) ? escape(text) : escape(text.replace(/#/g, meaning.includes('#{') ? '…' : 'n'))
const words = (option) => `<ul class="letters">\n${option.words.map(([text, meaning]) => `<li><b>${word(text, meaning, option)}</b> ${say(meaning)}</li>`).join('\n')}\n</ul>`
const vimOpt = await read('vim-opt.html')
await writeFile('site/vim-opt.html', vimOpt.replace('FORMATOPTIONS', () => words(options.find((option) => option.name === 'formatoptions'))))
const rows = (list) => `<table class="options">\n${list.map((option) => `<tr id="${option.name}"><td>${option.name}${option.short && ` <small>${option.short}</small>`}</td><td>${say(option.text)}${option.words.length ? words(option) : ''}</td></tr>`).join('\n')}\n</table>`
const letters = [...new Set(options.map((option) => option.name.startsWith('t_') ? 't_' : option.name[0]))]
const parts = letters.map((letter) => [letter === 't_' ? 'terminal codes' : letter, options.filter(({ name }) => letter === 't_' ? name.startsWith('t_') : name[0] === letter && !name.startsWith('t_'))])
await writeFile('site/options.html', (await read('options.html')).replaceAll('COUNT', options.filter(({ name }) => !name.startsWith('t_')).length)
  .replace('LINKS', () => parts.map(([name]) => `<a href="#${id(name)}">${name}</a>`).join('\n'))
  .replace('TABLES', () => parts.map(([name, list]) => `<h2 id="${id(name)}">${name}</h2>\n${rows(list)}`).join('\n')))
console.log(options.length, 'options of vim')
