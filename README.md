# whatis.nvim

[中文](README.zh-CN.md)

put your cursor on a magic number, a unix time, a cron schedule or an exit code and see what it means. you can [try it in the browser](https://cole-godfrey.github.io/whatis.nvim/) first.

![pressing K on 0x5f3759df says it's the fast inverse square root from quake iii. then it explains a cron schedule, a unix time, a file mode, an ip range, some base64 and a terminal color, and writes the same as notes at the end of each line](.github/demo.gif)

it works in neovim, [vs code](#in-vs-code), [zsh](#in-zsh), [nushell](#in-nushell), [kubectl](#in-kubectl), [tmux](#in-tmux), [kitty](#in-kitty), [wezterm](#in-wezterm), [helix](#in-helix-and-other-editors), [other terminals](#in-a-terminal) and [every mac app](#on-a-mac).

it also finds [comments and dates that are wrong](#wrong-comments), [lines in a neovim config that do nothing](#lines-that-do-nothing) and [what's broken in a kubernetes cluster](#in-kubectl).

some of what it knows:

| value | what it says |
| --- | --- |
| `0x5f3759df` | the fast inverse square root from quake iii |
| `*/15 9-17 * * 1-5` | every 15 minutes from 09:00 to 17:45, monday to friday, and the next three runs |
| `1767225600` | thu 2026-01-01 00:00:00 UTC, the same in your time zone, and how long ago that is |
| `0640` | rw-r-----, and who can do what |
| `tar -xzvf backup.tar.gz` | `x` takes the files out, `z` is for gzip, `v` prints each name and `f` says which archive. the same for `git`, `docker`, `curl` and about 400 others |
| `SimpleDateFormat("YYYY-MM-dd")` | what each part is and what it writes, and that `YYYY` is wrong around new year |
| `10.0.3.7/22` | 10.0.0.0 to 10.0.3.255, 1,024 addresses, private |
| `eyJhbGciOiJIUzI1NiJ9.eyJleHAi...` | what's in the token and whether it expired |
| `cGFzc3dvcmQxMjM=` | password123 |
| `postgres://ada:p%40ss@db/shop?sslmode=require` | the database shop on db, as ada with the password p@ss. always encrypted, but psql doesn't check who answers. the same for mysql, redis, mongodb, rabbitmq, sqlite, jdbc and .net |
| `\033[1;38;5;208m` | bold, text in color 208, shown in that color |
| `exit status 137` | stopped by signal 9: sigkill, often because memory ran out |
| `CrashLoopBackOff` | it keeps ending, so kubernetes waits longer before each new start, up to 5 minutes. it knows [about 600 statuses, messages, settings and labels of kubernetes and helm](https://cole-godfrey.github.io/whatis.nvim/kubernetes.html) |
| `rsync error: ... (code 23)` | some files weren't copied, the errors above say which. it knows the exit codes of [about 120 programs](https://cole-godfrey.github.io/whatis.nvim/exits.html), like `git`, `ffmpeg`, `pytest` and `xcodebuild` |
| `error.code === '23505'` | there's already a row with this value (postgres) |
| `# shellcheck disable=SC2086` | a variable without quotes. its value gets split at spaces and a * in it turns into file names |
| `FROM node:18-alpine` | node 18, no fixes since 2025-04-30, and which version gets them for longest |

<details>
<summary>more of them</summary>

| value | what it says |
| --- | --- |
| `0xcccccccd` | compilers multiply by this instead of dividing by 10 |
| `printf("%08.3f", x)` | a number with 3 digits after the point, at least 8 wide, zeros in front, so `0003.142`. also `{:>10,}` in python, `{:#?}` in rust and `{0:N2}` in .net |
| `set formatoptions-=cro` | new lines after a comment don't start with `//` anymore, and [why that often doesn't work](https://cole-godfrey.github.io/whatis.nvim/vim-opt.html#comments) |
| `/^#([0-9a-f]{3}){1,2}$/i` | what each piece of the regex matches, and a text that fits, like `#3f9` |
| `name=${path##*/}` | the name at the end of the path, without the folders. `/home/ada/cat.jpg` turns into `cat.jpg` |
| `oklch(0.637 0.237 25.331)` | red, `#fb2c36`, shown in that color |
| `e.keyCode === 13` | enter, and what new code writes instead |
| `minSdk = 24` | android 7.0 (nougat), from 2016 |
| `owners = ["099720109477"]` | canonical, ubuntu's images on aws |
| `arch=c000003e syscall=435` | clone3 on x86-64, starts a process or thread |
| `"^0.2.3"` | 0.2.3 and up, below 0.3.0 |
| `017f22e2-79b0-7cc3-98c4-dc0c0c07398f` | a version 7 uuid, made on 2022-02-22 at 19:22:22 UTC |
| `b24988ac-6180-42a0-ab88-20f7382dd24c` | the role contributor in azure |
| `S-1-5-32-544` | the group administrators in windows |
| `1.3.6.1.5.5.7.3.1` | serverAuth, for web servers |
| `CapEff: 00000000a80425fb` | what docker gives a container, unless told otherwise, with a list |
| `02:42:ac:11:00:02` | a container in docker with the ip 172.17.0.2 |
| `ASIAQNZGKIQY56JQ7WML` | an access key for aws that runs out after some hours, and its account number |
| `$2b$12$EixZaYVK1fsbw1Zf...` | a password, hashed with bcrypt in 4,096 rounds |
| `00000000: 1f8b 0800` | a gzip file, from the first line of `xxd` |
| `<34>` | critical, from signing in, at the start of a syslog line |
| `#1e1e2e` | very dark bluish gray |
| `\u200b` | zero width space |
| `localhost:5432` | postgres |
| `e3b0c44298fc1c14...` | sha-256 of nothing, so whatever got hashed was empty |
| `setTimeout(poll, 300000)` | 5 minutes |
| `client_max_body_size 10485760` | 10 MiB |
| `defaultMode: 420` | the file mode 0644, written as a decimal number |
| `runAsUser: 65532` | nonroot in distroless images |
| `cpu: 250m` | a quarter of a processor core |
| `make 2>&1 >/dev/null` | only the errors go to the next command |
| `set -euo pipefail` | stops at the first error, also inside a pipe, and at variables that were never set |
| `awk '!seen[$0]++'` | only the first of lines that are the same |
| `cd /d %~dp0` | the folder that a batch file is in, with a `\` at the end |
| `# vim: ts=8 sw=4 et` | a tab is 8 columns wide, indenting is 4 and the tab key writes spaces |
| `OBJ = $(SRC:.c=.o)` | SRC, with .c at the end of each name turned into .o, in a makefile |
| `OnCalendar=Mon..Fri 09:00` | at 09:00, monday to friday, and the next three runs |
| `RRULE:FREQ=MONTHLY;BYDAY=-1FR` | every month on the last friday |
| `TZ=Europe/Berlin` | what time it is there now, +01:00, in summer +02:00, and when the clock changes next |
| `CET-1CEST,M3.5.0,M10.5.0/3` | the same, from the rule |
| `de-CH` | german in switzerland, with numbers like `1’234’567.89` and dates like `24.12.2026` |
| `status: NXDOMAIN` | the dns server says this name doesn't exist |
| `"license": "MPL-2.0"` | the files with this code stay open when you change them. the rest of your program can have any license |
| `COLLATE utf8mb4_0900_ai_ci` | mysql treats a and A as the same, and also e and é |
| `alg: -7` | ES256 in passkeys, so ecdsa on the curve p-256 |
| `v=spf1 include:_spf.google.com ~all` | google workspace may send mail for this domain, everybody else looks suspicious |
| `arn:aws:s3:::logs` | the bucket, but not the files in it |
| `x86_64-unknown-linux-musl` | linux on 64-bit intel and amd, with musl |
| `ECDHE-RSA-AES128-SHA` | what each part of this tls cipher does, and that only old clients need it |
| `SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU` | the ssh key of github.com, so it's really github |
| `li:nth-child(3n+2)` | every third one: 2, 5, 8, 11 and so on |
| `clamp(1rem, 2.5vw, 2rem)` | 16px on screens up to 640px wide, 32px from 1280px on |
| `\033]0;title\007` | sets the title of the window |
| `^[[1;5C` | the key ctrl + right |
| `CVE-2021-44228` | log4shell, log4j ran code out of what it logged |
| `EXC_BAD_ACCESS (code=1, address=0x8)` | the program used a pointer that is nil or null, from xcode or a crash report |
| `Error Domain=NSCocoaErrorDomain Code=3840` | the json or plist isn't valid, often it's html or empty |
| `0xe8008015` | no provisioning profile on the iphone fits the app |
| `Exception code: 0xc0000005` | a program on windows touched memory it should not. the same for blue screens and about 1,600 [other codes](https://cole-godfrey.github.io/whatis.nvim/windows.html) |
| `0x800f0922` | the last steps of a windows update failed, often because the system reserved partition is full or a vpn is on |
| `EventCode=4625 Logon_Type=3` | a failed logon on windows, over the network |
| `userAccountControl: 66048` | a normal user in active directory, whose password never gets too old |
| `BUILTIN\Users:(OI)(CI)(RX)` | users may read and run what's in the folder, from `icacls`. it also reads sddl, like `D:(A;;FA;;;BA)` |
| `iPhone17,1` | iphone 16 pro. the same for ipads, watches and macs |
| `zsh: killed ./app` | something ended it at once, often because memory ran out, or on macs because its signature is broken |
| `RFC 2616, section 10.3` | http/1.1, replaced by rfc 9110, 9111 and 9112, and a link to that section |
| `PEP 572` | the walrus, `x := 1`, since python 3.8 |
| `git diff HEAD^2` | the second parent, so what the merge brought in |
| `676.5203681218851` | from the lanczos approximation of the gamma function |
| `43758.5453` | from the one-line random function that shaders copy from each other |

</details>

it also reads dates, iso durations, sizes like `128Mi`, signals like `SIGTERM`, log levels, protocol numbers, ssh keys, ulids, mongodb and discord ids, http statuses, hashes, html and unicode escapes, url encoding, user agents and plain hex, binary and octal, and it can tell which service an api key belongs to. the well-known numbers are all [on one page](https://cole-godfrey.github.io/whatis.nvim/numbers.html).

it knows about 1,600 error codes from linux, windows, macs, postgres, mysql, sql server, oracle, sqlite, mongodb, prisma, websockets, grpc, curl and others, 2,600 codes from linters and compilers like ruff, pylint, shellcheck, rust, go, typescript and visual c++, and 3,000 uuids that always mean the same, like the roles in azure and the permissions of microsoft graph. it also knows what 760 rfcs, 380 peps, 210 cwes and the security holes with a name are about, and [what every option in vim and neovim does](https://cole-godfrey.github.io/whatis.nvim/options.html). until when a version gets fixes comes from [endoflife.date](https://endoflife.date).

everything runs in lua inside neovim, so nothing you look at gets sent anywhere.

## install

it needs neovim 0.10 or newer and no other plugins. with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  'Cole-Godfrey/whatis.nvim',
  config = function()
    vim.lsp.enable('whatis') -- puts it on K, needs neovim 0.11
  end,
}
```

or with the plugin manager that comes with neovim 0.12:

```lua
vim.pack.add({ 'https://github.com/Cole-Godfrey/whatis.nvim' })
vim.lsp.enable('whatis')
```

## use

- `K` shows what a value means next to what your language servers say, but only when it's sure. that's what `vim.lsp.enable('whatis')` is for. it starts a small language server that runs inside neovim.
- `:Whatis` explains the value under the cursor, even if it has to guess, or else the next one on the line.
- `:Whatis 0x5f3759df` explains whatever you type after it.
- `:Whatis inline` writes a short note at the end of every line that has something to explain. run it again to turn that off.
- `:Whatis check` looks for [wrong comments](#wrong-comments) in the current folder.

![a kubernetes file with notes after the schedule, the image, a file mode and a number of seconds. a popup says that node 18 gets no fixes since 2025-04-30, and to use node 26 instead](.github/kube.png)

you can also give it a key of its own, which works on a selection too:

```lua
vim.keymap.set({ 'n', 'x' }, '<leader>k', '<Plug>(whatis)')
```

on neovim 0.10, or if you'd rather see one answer at a time, map `K` yourself instead. when it has nothing to say you get the lsp hover, or what `K` normally does:

```lua
vim.keymap.set('n', 'K', function()
  require('whatis').hover()
end)
```

## in a terminal

`wat` does the same outside the editor. give it a value, or pipe anything into it and it writes a note after every line that has something to explain:

![crontab -l piped into wat, with a note after each line like "at 09:00 every monday". below that, wat 1767225600 shows the time in utc and local time](.github/wat.png)

with `docker ps -a | wat` you see what `Exited (137)` means, for example.

`wat --look` shows the same text again with every value marked. go from one to the next with tab, move around with the arrow keys or click on one, and you see what it means. `q` closes it:

```sh
docker compose logs | wat --look
```

![a terminal where the values stand out and everything else is dimmed. a box explains a unix time, then a number from a hash function, a password in base64, a cron schedule and an exit code](.github/look.gif)

if you have the plugin, `wat` is already there. it runs in `nvim`, so you only have to link it into your `$PATH`. with lazy.nvim that's:

```sh
ln -s ~/.local/share/nvim/lazy/whatis.nvim/bin/wat ~/.local/bin/wat
```

without neovim, there's a program with everything built in. this gets the one for your linux machine or your mac:

```sh
curl -fLo ~/.local/bin/wat "https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/wat-$(uname -s)-$(uname -m)"
chmod +x ~/.local/bin/wat
```

the one for windows is on [the releases page](https://github.com/Cole-Godfrey/whatis.nvim/releases/latest), and with rust you can build it yourself with `cargo install --git https://github.com/Cole-Godfrey/whatis.nvim`.

## wrong comments

when a number changes, the comment next to it often doesn't. `wat --check` finds comments that say something else than the time, the size or the schedule they're about:

```
$ wat --check
.github/workflows/sync.yml:5:30: 0 */12 * * * is every 12 hours, the comment says every 4 hours
src/session.ts:14:32: 60 * 60 * 24 * 7 is 7 days, the comment says 1 day
src/upload.go:28:38: 128 << 20 is 128 MB, the comment says 64MB
```

it also finds date formats with a wrong letter. `new SimpleDateFormat("YYYY-MM-dd")` in java and `dateFormat = "YYYY-MM-dd"` in swift write `2027-12-28` in the last days of 2026, because `YYYY` is the year that the week belongs to.

and it finds schedules like `0 9 1-7 * 1`. that looks like the first monday of the month, but cron runs it on each of the first seven days and on every monday.

it goes through every file that git knows, or the files and folders you name. if it complains about something that's fine, write `wat-ignore` into a comment on that line. in neovim, `:Whatis check` puts the same into the quickfix list, and with `vim.lsp.enable('whatis')` you get a warning while you write, and `gra` on it writes what's right.

![a typescript file in neovim with a yellow warning next to four lines, like "60 * 60 * 24 * 7 is 7 days, the comment says 1 day"](.github/check.png)

in 7,941 projects on github, [1 in 160 comments like these was wrong](https://cole-godfrey.github.io/whatis.nvim/comments.html). [in these programs, 2027 starts on december 27](https://cole-godfrey.github.io/whatis.nvim/years.html), and [these monthly jobs run ten times a month](https://cole-godfrey.github.io/whatis.nvim/monthly.html). on each of these pages you can also check a repository without installing anything.

in a github workflow, these steps fail when there's a wrong one, and show it next to its line:

```yaml
- uses: actions/checkout@v7
- uses: Cole-Godfrey/whatis.nvim@v0.23.0
```

## lines that do nothing

many lines in a neovim config do nothing, because neovim does the same without them, or because it ignores them. with `vim.lsp.enable('whatis')` they turn gray while you edit your config, and `gra` on one deletes it or writes what works:

![options.lua in neovim. five lines are gray, like opt.hlsearch = true with the note "neovim does this anyway", and so is a noremap = true. gra deletes all of these at once, and turns set formatoptions-=cro into an autocommand](.github/config.gif)

`:Whatis config` puts all of them into the quickfix list, and `wat --config` prints them. it reads your whole config, so it knows when another file changes an option first, and it stays quiet about the options that lazyvim, astronvim or nvchad change. it never runs any of it.

[3 of 4 configs on github have a line like that](https://cole-godfrey.github.io/whatis.nvim/config.html). you can check yours on that page too.

## in vs code

![hovering over a cron schedule shows its next runs, and hovering over 0x811c9dc5 says it's where the 32-bit fnv hash starts. a comment next to 60 * 60 * 1000 says 30 minutes, and a quick fix writes 1 hour](.github/vscode.gif)

get it [from the marketplace](https://marketplace.visualstudio.com/items?itemName=cole-godfrey.whatis), or with `code --install-extension cole-godfrey.whatis`. it needs nothing else.

cursor and other editors made from vs code have a different store. for these, download [whatis.vsix](https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/whatis.vsix) and pick "install from vsix" in the menu of the extensions.

## in zsh

press alt+k while you type a command to see what each part of it does. and when a command fails, a line below it says what its exit code means:

![alt+k on find . -name '*.log' -size +10M -mtime +30 -delete lists what each part does, like "changed at least 31 days ago". then curl -sf fails without a word, and the line below says "curl 7: couldn't connect, nothing listens there or something blocks it"](.github/zsh.gif)

it needs either `nvim` or [the program](#in-a-terminal) in your `$PATH`. with [antidote](https://antidote.sh), add this to your `.zsh_plugins.txt`. zinit, antigen and most others take the same name:

```
Cole-Godfrey/whatis.nvim
```

with oh my zsh, run this and add `whatis` to the plugins in your `.zshrc`:

```sh
git clone --depth 1 https://github.com/Cole-Godfrey/whatis.nvim ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/whatis
```

or, if you already have it from lazy.nvim, add this to your `.zshrc`:

```sh
source ~/.local/share/nvim/lazy/whatis.nvim/whatis.plugin.zsh
```

if your terminal keeps alt for itself, press esc and then k. in vi mode it's `K` in normal mode. on an empty line, the key says what the last exit code meant.

to change the key, or which codes and programs don't get a line, set these before the plugin gets loaded. `WHATIS_QUIET=all` turns all of the lines off:

```sh
WHATIS_KEY='^[k'
WHATIS_QUIET=(1 126 127 130 141 146 148 git make ls)
```

## in nushell

press alt+k while you type, and a list says what each part of the line does. it explains nushell's own commands and yours with the texts from their help, and about 400 other programs. when one of those fails, a line says what its exit code means:

![alt+k on tar -tzvf old.tar.gz | lines | where $it ends-with .log | first 3 lists what tar, its flags, lines, where and first do. then curl -sf fails without a word, and the line below says "curl 7: couldn't connect, nothing listens there or something blocks it"](.github/nu.gif)

it needs nushell 0.116 or newer, and either `nvim` or [the program](#in-a-terminal) in your `$PATH`. with the program, this gets [whatis.nu](whatis.nu) and adds it to your config:

```nu
let scripts = $nu.default-config-dir | path join scripts
mkdir $scripts
http get https://raw.githubusercontent.com/Cole-Godfrey/whatis.nvim/main/whatis.nu | save -f ($scripts | path join whatis.nu)
"use whatis.nu\n" | save --append $nu.config-path
```

with `nvim`, the file has to stay in the plugin's folder. if you use lazy.nvim, add this to your `config.nu` instead:

```nu
use ~/.local/share/nvim/lazy/whatis.nvim/whatis.nu
```

`whatis 1767225600` explains a value and gives it back as a record, so `whatis 1767225600 | get utc` works too.

to change the key, or which codes and programs don't get a line, set these in front of `use`. with `all` in the list, none of them get one:

```nu
$env.WHATIS_KEY = { modifier: alt, keycode: char_k }
$env.WHATIS_QUIET = [1 126 127 130 141 146 148 git make ls]
```

## in kubectl

`kubectl whatis wrong` finds everything that's wrong in a namespace, or with `-A` in the whole cluster, and says why:

![kubectl whatis wrong lists a pod that can't reach its database, with the end of its log, one whose liveness probe asks the wrong port, an image with a typo and a service whose labels no pod has, each with the reason](.github/kubectl.gif)

it looks at pods, nodes, jobs, volumes, services, ingresses and autoscalers. all it runs is `kubectl get` and `kubectl logs`, so it changes nothing, sees only what you may see, and the cluster doesn't need anything new. it doesn't ask an ai either. it ends with 1 if it found something, so a script can use it after a deployment.

`kubectl whatis wrong deploy web` only looks at one thing and what belongs to it, like its pods and their nodes, volumes and services.

you can also put `whatis` in front of other commands. you get what kubectl always prints, with a note behind each line that needs one:

```
$ kubectl whatis get pods
NAME                   READY   STATUS      RESTARTS   AGE
api-6d4b75cb6d-hwktp   0/1     OOMKilled   3          2m    memory ran out, most of the time because the container hit its limit, so the kernel ended it
web-7c5ddbdf54-9jx2v   1/1     Running     0          2m
```

and `kubectl whatis CrashLoopBackOff` explains one word, number or message.

you get it with [krew](https://krew.sigs.k8s.io):

```sh
kubectl krew install --manifest-url https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/whatis.yaml
```

or without it, because kubectl takes every program in your `$PATH` whose name starts with `kubectl-`:

```sh
curl -fLo ~/.local/bin/kubectl-whatis "https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/wat-$(uname -s)-$(uname -m)"
chmod +x ~/.local/bin/kubectl-whatis
```

that's the same program as [`wat`](#in-a-terminal), so if you have that already, a link with the name `kubectl-whatis` is enough.

in [k9s](https://k9scli.io), shift+w can show what's wrong with the thing you're on. `k9s info` says where its plugins file is, and this goes into it:

```yaml
plugins:
  whatis:
    shortCut: Shift-W
    description: What's wrong
    scopes: [pods, deployments, statefulsets, daemonsets, jobs, cronjobs, services, ingresses, pvc, hpa]
    command: sh
    args:
      - -c
      - KUBECONFIG="$KUBECONFIG" CLICOLOR_FORCE=1 kubectl whatis wrong $RESOURCE_NAME $NAME -n $NAMESPACE --context $CONTEXT | less -R
```

## in kitty

press `f1` and every value on the screen gets marked, like in the clip above. or hold alt and click on one to see what it means right away.

get [`wat`](#in-a-terminal) first and put [whatis.py](whatis.py) next to your `kitty.conf`:

```sh
curl -fLo ~/.config/kitty/whatis.py https://raw.githubusercontent.com/Cole-Godfrey/whatis.nvim/main/whatis.py
```

then add these two lines to `kitty.conf`:

```conf
map f1 kitten whatis.py
mouse_map alt+left press grabbed,ungrabbed kitten whatis.py click
```

## in wezterm

press ctrl+shift+e, and a list says what each value on the screen means. or hold alt and click on one:

![docker ps, docker logs and crontab -l in wezterm. a list says that 137 is "stopped by signal 9: sigkill, often because memory ran out", 536870912 is 512 MiB, and what the error 40P01 and the schedule mean. then alt and a click on a unix time show when that was](.github/wezterm.gif)

it needs wezterm 20240203 or newer and nothing else. put this in your `wezterm.lua`, right before `return config`:

```lua
local whatis = wezterm.plugin.require('https://github.com/Cole-Godfrey/whatis.nvim')
whatis.apply_to_config(config)
```

in the list, enter says more about a value. if something is selected, ctrl+shift+e explains only that. in programs that use the mouse, like vim, hold shift too when you click.

this changes the key or the click, and `false` turns one of them off:

```lua
whatis.apply_to_config(config, { key = 'E', mods = 'CTRL|SHIFT', click = 'ALT' })
```

to update it, press ctrl+shift+l and run `wezterm.plugin.update_all()`.

## in tmux

hold alt and click on a value in any pane, and a popup says what it means. that works in logs, in `less` and on other machines over ssh:

![clicking on a cron schedule, a token and an exit code in a log, with a popup next to each one](.github/tmux.gif)

it needs tmux 3.2, `set -g mouse on`, and either `nvim` or [the program](#in-a-terminal) in your `$PATH`. with [tpm](https://github.com/tmux-plugins/tpm), add this to your `tmux.conf`:

```tmux
set -g @plugin 'Cole-Godfrey/whatis.nvim'
```

or, if you already have it from lazy.nvim:

```tmux
run-shell ~/.local/share/nvim/lazy/whatis.nvim/whatis.tmux
```

for a key that does the same in copy mode, or another click if your terminal keeps alt+click for itself, set these before that line:

```tmux
set -g @whatis-key K
set -g @whatis-click C-MouseUp1Pane
```

since tmux 3.3 there can also be a key that marks every value in the pane, like in [this clip](#in-a-terminal). with this it's the prefix and then `e`:

```tmux
set -g @whatis-look e
```

## in helix and other editors

`wat --lsp` is a language server. it answers when you ask for the docs of what's under your cursor (`space` `k` in helix), sends the notes as inlay hints and warns about [wrong comments](#wrong-comments), which it can also fix:

![space k on 0x5f3759df in helix says it's the fast inverse square root from quake iii, and the other lines have notes at the end](.github/helix.png)

get [`wat`](#in-a-terminal) first. in helix, you then add it to the languages you want it in. this goes into `~/.config/helix/languages.toml`:

```toml
[language-server.whatis]
command = "wat"
args = ["--lsp"]

[[language]]
name = "c"
language-servers = ["clangd", "whatis"]
```

`space` `k` asks all of them. inlay hints only come from the first one in the list that has any, and only with `display-inlay-hints = true` under `[editor.lsp]` in your `config.toml`.

other editors work the same way if they can run more than one language server for a file.

## on a mac

[whatis-mac](https://github.com/Cole-Godfrey/whatis-mac) is a small app that does the same in every other app. select a value in a log, a mail or a web page, press ⇧⌘E, and a window next to your pointer says what it means.

if you only want to look something up, here are [all of apple's error numbers and crash codes it knows](https://cole-godfrey.github.io/whatis.nvim/apple.html), [the ones from windows](https://cole-godfrey.github.io/whatis.nvim/windows.html), [the exit codes](https://cole-godfrey.github.io/whatis.nvim/exits.html) and [what kubernetes says](https://cole-godfrey.github.io/whatis.nvim/kubernetes.html).

## settings

you only need `setup` if you want to change something. these are the defaults:

```lua
require('whatis').setup({
  border = nil, -- of the popup. without one it follows 'winborder'
  utc = false, -- show the times in notes in utc instead of your time zone
  check = true, -- warn about wrong comments, dates and schedules
  -- what gets a note
  inline = {
    'aws id', 'capabilities', 'constant', 'cron', 'duration', 'error code', 'exit code', 'ip', 'key code', 'kubernetes',
    'linter code', 'mode', 'oid', 'protocol', 'sid', 'size', 'support', 'system call', 'time zone', 'unix time', 'uuid',
    'version', 'windows',
  },
  kinds = {},
})
```

with `kinds` you can turn something off or teach it your own values:

```lua
require('whatis').setup({
  kinds = {
    base64 = false,
    ticket = {
      pattern = 'ABC%-%d+', -- a lua pattern
      explain = function(text)
        return 'https://tickets.example.com/' .. text
      end,
    },
  },
})
```

`:h whatis` has the names of everything it knows and the rest of the api.

## missing a number?

the well-known numbers are plain lists. most are in [constants.lua](lua/whatis/constants.lua), the ones with a decimal point are in [decimals.lua](lua/whatis/decimals.lua), and the tables that hash functions use are in [tables.lua](lua/whatis/tables.lua). error codes are in [errors.lua](lua/whatis/errors.lua), linter codes in [lints.lua](lua/whatis/lints.lua), versions in [versions.lua](lua/whatis/versions.lua), commands and their flags in [commands.lua](lua/whatis/commands.lua), rfcs and other standards in [standards.lua](lua/whatis/standards.lua), uuids in [uuids.lua](lua/whatis/uuids.lua) and other codes, like keys and system calls, in [codes.lua](lua/whatis/codes.lua). if you know one that should be in there, open an issue or a pull request and say where it comes from. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to add one.
