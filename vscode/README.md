# whatis

hover over a magic number, a unix time, a cron schedule, an error code, a regex or a token and see what it means.

![hovering over a cron schedule shows its next runs, and hovering over 0x811c9dc5 says it's where the 32-bit fnv hash starts. a comment next to 60 * 60 * 1000 says 30 minutes, and a quick fix writes 1 hour](https://github.com/Cole-Godfrey/whatis.nvim/raw/main/.github/vscode.gif)

- what it's sure about gets written at the end of the line. `"whatis.notes": false` turns that off.
- it warns about comments that say something else than the number or the schedule next to them, and the quick fix writes what's right. [these projects](https://cole-godfrey.github.io/whatis.nvim/comments.html) had some.
- it also warns about date formats with a wrong letter, like `YYYY-MM-dd` in java and swift, which [writes the next year](https://cole-godfrey.github.io/whatis.nvim/years.html) in the last days of december. and about schedules like `0 9 1-7 * 1`, which looks like the first monday of the month but [runs ten times a month](https://cole-godfrey.github.io/whatis.nvim/monthly.html).
- `whatis: look for wrong comments, dates and schedules in this folder` goes through all your files. `"whatis.check": false` turns the warnings off, and `wat-ignore` in a comment does it for one line.
- everything runs on your computer, so nothing you look at gets sent anywhere.

some of what it knows:

| value | what it says |
| --- | --- |
| `0x5f3759df` | the fast inverse square root from quake iii |
| `*/15 9-17 * * 1-5` | every 15 minutes from 09:00 to 17:45, monday to friday, and the next three runs |
| `1767225600` | thu 2026-01-01 00:00:00 UTC, the same in your time zone, and how long ago that is |
| `0640` | rw-r-----, and who can do what |
| `10.0.3.7/22` | 10.0.0.0 to 10.0.3.255, 1,024 addresses, private |
| `eyJhbGciOiJIUzI1NiJ9.eyJleHAi...` | what's in the token and whether it expired |
| `exit status 137` | stopped by signal 9: sigkill, often because memory ran out |
| `rsync error: ... (code 23)` | some files weren't copied, the errors above say which. it knows the exit codes of [about 120 programs](https://cole-godfrey.github.io/whatis.nvim/exits.html), like `git`, `ffmpeg`, `pytest` and `xcodebuild` |
| `0x80070005`, `-1073741819` | no permission, and a crash from memory the program should not touch. it knows about 1,600 [codes of windows](https://cole-godfrey.github.io/whatis.nvim/windows.html) and 900 [of macs and iphones](https://cole-godfrey.github.io/whatis.nvim/apple.html) |
| `EventCode=4625 Logon_Type=3` | a failed logon on windows, over the network |
| `/^#([0-9a-f]{3}){1,2}$/i` | what each piece of the regex matches, and a text that fits, like `#3f9` |
| `error.code === '23505'` | there's already a row with this value (postgres) |
| `# shellcheck disable=SC2086` | a variable without quotes. its value gets split at spaces and a * in it turns into file names |
| `postgres://ada:p%40ss@db/shop?sslmode=require` | the database shop on db, as ada with the password p@ss. always encrypted, but psql doesn't check who answers. the same for mysql, redis, mongodb, rabbitmq, sqlite, jdbc and .net |
| `FROM node:18-alpine` | node 18, no fixes since 2025-04-30, and which version gets them for longest |

there's [a longer list on github](https://github.com/Cole-Godfrey/whatis.nvim#readme), where it also comes for neovim, helix, tmux, kitty and terminals. if it should know something and doesn't, [tell me](https://github.com/Cole-Godfrey/whatis.nvim/issues).
