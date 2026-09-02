use std::path::{Path, PathBuf};
use std::env;

pub fn find_executable<P: AsRef<Path>>(exe_name: P) -> Option<PathBuf> {
    env::var_os("PATH").and_then(|paths| {
        env::split_paths(&paths)
            .filter_map(|dir| {
                let full_path = dir.join(&exe_name);
                if full_path.is_file() { Some(full_path) } else { None }
            })
            .next()
    })
}
