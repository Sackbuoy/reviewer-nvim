use std::ffi::OsStr;
use std::path::{Path, PathBuf};
use std::env;
use std::process::Command;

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

pub fn execute_bin(bin: &String, args: &[&str]) -> Result<String, String> {
    let mut cmd = Command::new(bin);
    for arg in args {
        cmd.arg(arg);
    }

    let command_string = format!(
        "{} {}",
        cmd.get_program().to_string_lossy(),
        cmd.get_args()
            .map(OsStr::to_string_lossy)
            .collect::<Vec<_>>()
            .join(" ")
    );

    let output = cmd
        .output()
        .expect(format!("Failed to execute command: {}", command_string).as_str());

    if !output.status.success() {
        return Err(format!("Failed to execute command: {}", command_string));
    }

    match String::from_utf8(output.stdout) {
        Ok(val) => Ok(val),
        Err(err) => Err(format!("failed to read utf8: {}", err)),
    }
}

