// puts the plugin's lua files into one
use std::{env, fs, path::Path};

fn add(dir: &Path, module: &str, out: &mut String) {
    let mut entries: Vec<_> = fs::read_dir(dir)
        .unwrap()
        .map(|e| e.unwrap().path())
        .collect();
    entries.sort();
    for path in entries {
        let name = path.file_stem().unwrap().to_str().unwrap();
        let name = if name == "init" {
            module.to_string()
        } else {
            format!("{module}.{name}")
        };
        if path.is_dir() {
            add(&path, &name, out);
        } else {
            let code = fs::read_to_string(&path).unwrap();
            out.push_str(&format!(
                "package.preload['{name}'] = function(...)\n{code}\nend\n"
            ));
        }
    }
}

fn main() {
    let lua = Path::new("../lua/whatis");
    let mut out = fs::read_to_string("vim.lua").unwrap();
    add(lua, "whatis", &mut out);
    fs::write(
        Path::new(&env::var("OUT_DIR").unwrap()).join("whatis.lua"),
        out,
    )
    .unwrap();
    println!("cargo:rerun-if-changed=vim.lua");
    println!("cargo:rerun-if-changed=../lua/whatis");
}
