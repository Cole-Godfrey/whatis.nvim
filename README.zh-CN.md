# whatis.nvim

[english](README.md)

把光标放在代码或日志里的一个值上，就能看到它是什么意思。可以在 [Neovim](#neovim)、[VS Code](#vs-code)、[命令行](#命令行)、[zsh、nushell、kubectl、kitty、WezTerm、tmux、Helix](#其他地方) 和[任何 Mac 应用](https://github.com/Cole-Godfrey/whatis-mac)里使用，也可以先[在浏览器里试一下](https://cole-godfrey.github.io/whatis.nvim/)。它还能找出[和代码对不上的注释](#写错的注释)。

![在 0x5f3759df 上按 K，显示这是《雷神之锤 III》里的快速平方根倒数。接着解释 cron 表达式、Unix 时间、文件权限、IP 段、base64 和终端颜色，并把说明写在每一行末尾](.github/demo.gif)

它认识的一部分内容：

| 值 | 说明 |
| --- | --- |
| `0x5f3759df` | 《雷神之锤 III》里的快速平方根倒数 |
| `*/15 9-17 * * 1-5` | 周一到周五，09:00 到 17:45，每 15 分钟一次，并列出接下来三次运行的时间 |
| `1767225600` | 2026-01-01 00:00:00 UTC，你所在时区的时间，以及距离现在多久 |
| `0640` | rw-r-----，以及谁可以做什么 |
| `tar -xzvf backup.tar.gz` | 每个参数的作用。`git`、`docker`、`curl` 等约 400 个命令也可以 |
| `/^#([0-9a-f]{3}){1,2}$/i` | 正则的每一段匹配什么，并给出一个符合的例子 |
| `SimpleDateFormat("YYYY-MM-dd")` | 每个字母的意思和输出结果，并提醒 `YYYY` 在年底会出错 |
| `10.0.3.7/22` | 10.0.0.0 到 10.0.3.255，1,024 个地址，私有网段 |
| `eyJhbGciOiJIUzI1NiJ9.eyJleHAi...` | JWT 里的内容，以及有没有过期 |
| `exit status 137` | 被 9 号信号 SIGKILL 结束，多半是内存不够 |
| `rsync error: ... (code 23)` | 有些文件没有复制成功，具体是哪些看上面的报错。认识[约 120 个程序](https://cole-godfrey.github.io/whatis.nvim/exits.html)的退出码，比如 `git`、`ffmpeg`、`pytest`、`xcodebuild` |
| `-1073741819`、`0x80070005` | Windows 的错误码：访问了不该访问的内存，没有权限。这里有[约 1,600 个](https://cole-godfrey.github.io/whatis.nvim/windows.html) |
| `EventCode=4625 Logon_Type=3` | 有人通过网络登录 Windows 失败 |
| `0x8badf00d`、`-1009` | iOS 应用太久没有响应，被系统结束；没有网络连接。这里有[约 900 个](https://cole-godfrey.github.io/whatis.nvim/apple.html) |
| `error.code === '23505'` | 表里已经有这个值了（postgres） |
| `postgres://ada:p%40ss@db/shop?sslmode=require` | 用户 ada 用密码 p@ss 连接 db 上的数据库 shop。连接总是加密的，但 psql 不会检查对方是谁。MySQL、Redis、MongoDB、RabbitMQ、SQLite、JDBC 和 .NET 的写法也认识 |
| `FROM node:18-alpine` | Node 18，2025-04-30 之后不再有修复，以及哪个版本支持得最久 |
| `minSdk = 24` | Android 7.0，2016 年发布 |

完整的表格在[英文 README](README.md) 里。软件里的说明目前只有英文。

所有说明都在本地完成，不联网。

## VS Code

![把鼠标放在 cron 表达式上会显示接下来几次运行的时间，注释写错时可以一键改正](.github/vscode.gif)

从[扩展市场](https://marketplace.visualstudio.com/items?itemName=cole-godfrey.whatis)安装，或者运行 `code --install-extension cole-godfrey.whatis`，不需要其他东西。

Cursor 等基于 VS Code 的编辑器用的是另一个市场。请下载 [whatis.vsix](https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/whatis.vsix)，再从扩展菜单里选择“从 VSIX 安装”。

## Neovim

需要 0.10 或更新的版本，不依赖其他插件。用 [lazy.nvim](https://github.com/folke/lazy.nvim) 安装：

```lua
{
  'Cole-Godfrey/whatis.nvim',
  config = function()
    vim.lsp.enable('whatis') -- 按 K 就能看到说明，需要 neovim 0.11
  end,
}
```

- `K` 会在语言服务器的说明旁边显示这个值的意思。
- `:Whatis` 解释光标下的值。
- `:Whatis inline` 在每一行末尾写上简短的说明，再运行一次就关闭。
- `:Whatis check` 在当前目录里查找[写错的注释](#写错的注释)。
- `:Whatis config` 列出 Neovim 配置里不起作用的行。

## 命令行

把任何输出交给 `wat`，它会在行尾写上说明，比如 `docker ps -a | wat`。`wat --look` 会标出所有的值，用 Tab 一个个查看：

```sh
docker compose logs | wat --look
```

![终端里的值被标出来，其他文字变暗，旁边的窗口解释当前的值](.github/look.gif)

安装到 Linux 或 Mac（Windows 版在 [releases](https://github.com/Cole-Godfrey/whatis.nvim/releases/latest) 里）：

```sh
curl -fLo ~/.local/bin/wat "https://github.com/Cole-Godfrey/whatis.nvim/releases/latest/download/wat-$(uname -s)-$(uname -m)"
chmod +x ~/.local/bin/wat
```

## 写错的注释

改了数字，旁边的注释却常常忘了改。`wat --check` 会找出和代码对不上的注释：

```
$ wat --check
.github/workflows/sync.yml:5:30: 0 */12 * * * is every 12 hours, the comment says every 4 hours
src/session.ts:14:32: 60 * 60 * 24 * 7 is 7 days, the comment says 1 day
src/upload.go:28:38: 128 << 20 is 128 MB, the comment says 64MB
```

它也会找出两种常见的错误：

- 日期格式里的 `YYYY` 是“这一周所属的年份”，在 2026 年最后几天可能会写成 2027 年。[这些程序就是这样](https://cole-godfrey.github.io/whatis.nvim/years.html)。
- `0 9 1-7 * 1` 看起来是“每月第一个周一”，其实 1 到 7 号和每个周一都会运行。[这些任务每个月运行十次](https://cole-godfrey.github.io/whatis.nvim/monthly.html)。

在这两个页面上可以直接检查一个 GitHub 仓库，不用安装。

## 其他地方

- [zsh](README.md#in-zsh)：输入命令时按 alt+k，说明每个参数的作用。命令失败时，下面会有一行说明退出码的意思。
- [nushell](README.md#in-nushell)：同样的功能，也能说明 nushell 自带的命令。
- [kubectl](README.md#in-kubectl)：`kubectl whatis wrong` 找出集群里所有的问题，并说明原因，不用 AI。
- [kitty](README.md#in-kitty)：按 `f1` 标出屏幕上所有的值，或者按住 alt 点击其中一个。
- [WezTerm](README.md#in-wezterm)：按 ctrl+shift+e 列出屏幕上每个值的意思，或者按住 alt 点击其中一个。
- [tmux](README.md#in-tmux)：按住 alt 点击一个值，会弹出说明。
- [Helix 和其他编辑器](README.md#in-helix-and-other-editors)：`wat --lsp` 是一个语言服务器。
- [Mac 菜单栏应用](https://github.com/Cole-Godfrey/whatis-mac)：在任何应用里选中文字，再按 ⇧⌘E。

## 反馈

如果它解释错了，或者有不认识的值，欢迎[提 issue](https://github.com/Cole-Godfrey/whatis.nvim/issues)，写中文也可以。
