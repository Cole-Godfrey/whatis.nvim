//! bin/wat without neovim: the same lua, and the few things it needs from outside
use mlua::{Lua, Result, String as Text, Variadic};
use std::io::IsTerminal;
use std::process::{exit, Command};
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
                found.push([entry.file_name().to_string_lossy().into_owned(), kind.into()]);
            }
            Ok(found)
        })?,
    )?;
    outside.set(
        "run",
        lua.create_function(|lua, args: Variadic<String>| {
            let out = Command::new(&args[0]).args(&args[1..]).output();
            lua.create_string(out.map(|o| o.stdout).unwrap_or_default())
        })?,
    )?;
    lua.globals().set("outside", outside)?;
    lua.load(include_str!(concat!(env!("OUT_DIR"), "/whatis.lua")))
        .set_name("=whatis")
        .exec()?;
    let args: Vec<String> = std::env::args().skip(1).collect();
    lua.load("require('whatis.cli')({ ... })")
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
