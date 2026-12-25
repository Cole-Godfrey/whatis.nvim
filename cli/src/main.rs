//! bin/wat without neovim: the same lua, and the few things it needs from outside
use mlua::{Function, Lua, Result, String as Text, Variadic};
use std::io::{stderr, BufRead, BufReader, IsTerminal, Read, Write};
use std::process::{exit, Command, Stdio};
use std::thread;
use unicode_width::UnicodeWidthStr;

fn run() -> Result<()> {
    let lua = Lua::new();
    let outside = lua.create_table()?;
    outside.set(
        "is_tty",
        lua.create_function(|_, handle: u8| {
            Ok(if handle == 0 {
                std::io::stdin().is_terminal()
            } else {
                std::io::stdout().is_terminal()
            })
        })?,
    )?;
    outside.set(
        "env",
        lua.create_function(|_, name: String| Ok(std::env::var(name).ok()))?,
    )?;
    outside.set(
        "width",
        lua.create_function(|_, text: Text| Ok(text.to_string_lossy().width()))?,
    )?;
    outside.set(
        "stat",
        lua.create_function(|_, path: String| {
            Ok(std::fs::metadata(path)
                .ok()
                .map(|m| if m.is_dir() { "directory" } else { "file" }))
        })?,
    )?;
    outside.set(
        "list",
        lua.create_function(|_, path: String| {
            let mut found = Vec::new();
            for entry in std::fs::read_dir(path)?.flatten() {
                let kind = match entry.file_type()? {
                    kind if kind.is_dir() => "directory",
                    kind if kind.is_file() => "file",
                    _ => "link",
                };
                found.push([
                    entry.file_name().to_string_lossy().into_owned(),
                    kind.into(),
                ]);
            }
            Ok(found)
        })?,
    )?;
    // what a program prints, its exit code and what it complains about. without a code there's no such program
    outside.set(
        "run",
        lua.create_function(|lua, args: Variadic<String>| {
            Ok(match Command::new(&args[0]).args(&args[1..]).output() {
                Ok(o) => (
                    lua.create_string(o.stdout)?,
                    Some(o.status.code().unwrap_or(1)),
                    lua.create_string(o.stderr)?,
                ),
                Err(err) => (
                    lua.create_string("")?,
                    None,
                    lua.create_string(err.to_string())?,
                ),
            })
        })?,
    )?;
    // hands over every line a program prints as soon as it's there, and at the end its exit code and complaints.
    // without a function for the lines, the program gets the terminal for itself
    outside.set(
        "lines",
        lua.create_function(
            |lua,
             (args, each): (Vec<String>, Option<Function>)|
             -> Result<(Option<i32>, Option<Text>)> {
                let mut command = Command::new(&args[0]);
                command.args(&args[1..]);
                if each.is_some() {
                    command.stdout(Stdio::piped()).stderr(Stdio::piped());
                }
                let Ok(mut child) = command.spawn() else {
                    return Ok((None, None));
                };
                let complaints = child.stderr.take().map(|mut err| {
                    thread::spawn(move || {
                        let (mut all, mut part) = (Vec::new(), [0; 4096]);
                        while let Ok(n @ 1..) = err.read(&mut part) {
                            let _ = stderr().write_all(&part[..n]);
                            all.extend_from_slice(&part[..n]);
                        }
                        all
                    })
                });
                if let (Some(each), Some(out)) = (each, child.stdout.take()) {
                    let mut out = BufReader::new(out);
                    let mut line = Vec::new();
                    while out.read_until(b'\n', &mut line).unwrap_or(0) > 0 {
                        if each.call::<Option<bool>>(lua.create_string(&line)?)? == Some(false) {
                            let _ = child.kill(); // nobody reads what we print any more
                            break;
                        }
                        line.clear();
                    }
                }
                let code = child.wait().ok().and_then(|s| s.code()).unwrap_or(1);
                let complaints = complaints.and_then(|t| t.join().ok()).unwrap_or_default();
                Ok((Some(code), Some(lua.create_string(complaints)?)))
            },
        )?,
    )?;
    lua.globals().set("outside", outside)?;
    lua.load(include_str!(concat!(env!("OUT_DIR"), "/whatis.lua")))
        .set_name("=whatis")
        .exec()?;
    let args: Vec<String> = std::env::args().collect();
    lua.load("require('whatis.cli')({ select(2, ...) }, (...))")
        .call(Variadic::from_iter(args))
}

// windows changes line ends unless it's told that these are bytes
#[cfg(windows)]
fn keep_bytes() {
    extern "C" {
        fn _setmode(handle: i32, mode: i32) -> i32;
    }
    const O_BINARY: i32 = 0x8000;
    for handle in [0, 1] {
        unsafe { _setmode(handle, O_BINARY) };
    }
}

fn main() {
    #[cfg(windows)]
    keep_bytes();
    if let Err(err) = run() {
        eprintln!("wat: {err}");
        exit(2);
    }
}
