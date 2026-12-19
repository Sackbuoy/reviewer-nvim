use std::io::Write;
use std::path::{Path, PathBuf};
use std::env;
use std::process::{Command, Stdio};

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

    // Short form for messages: "gh pr checkout 12" rather than the full path and jq filter.
    let short = std::iter::once(
        Path::new(bin).file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_else(|| bin.clone()),
    )
    .chain(args.iter().take_while(|a| !a.starts_with('-')).take(3).map(|a| a.to_string()))
    .collect::<Vec<_>>()
    .join(" ");

    let output = match cmd.output() {
        Ok(o) => o,
        Err(err) => return Err(format!("could not run `{}`: {}", short, err)),
    };

    if !output.status.success() {
        let stderr: String;
        match String::from_utf8(output.stderr) {
            Ok(val) => stderr = val,
            Err(err) => return Err(format!("failed to read stderr from command: {}", err)),
        };
        let detail = stderr.trim();
        let detail = if detail.is_empty() { format!("exit status {}", output.status) } else { detail.to_string() };
        return Err(format!("`{}` failed: {}", short, detail));
    }

    let stdout: String;
    match String::from_utf8(output.stdout) {
        Ok(val) => stdout = val,
        Err(err) => return Err(format!("failed to read stdout as utf8: {}", err)),
    }

    Ok(stdout)
}

/// Like `execute_bin` but writes `input` to the child's stdin before reading output.
/// The stdin pipe is closed after writing so the child sees EOF.
pub fn execute_bin_with_stdin(bin: &String, args: &[&str], input: &str) -> Result<String, String> {
    let mut cmd = Command::new(bin);
    for arg in args {
        cmd.arg(arg);
    }
    cmd.stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped());

    let mut child = cmd
        .spawn()
        .map_err(|e| format!("failed to spawn command: {}", e))?;

    // Write all input then drop the handle to signal EOF to the child.
    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(input.as_bytes())
            .map_err(|e| format!("failed to write to stdin: {}", e))?;
        // stdin drops here, closing the pipe
    }

    let output = child
        .wait_with_output()
        .map_err(|e| format!("failed to wait for command: {}", e))?;

    if !output.status.success() {
        let stderr = String::from_utf8(output.stderr).unwrap_or_default();
        let stdout = String::from_utf8(output.stdout).unwrap_or_default();
        return Err(format!("command failed\nstdout: {}\nstderr: {}", stdout, stderr));
    }

    String::from_utf8(output.stdout)
        .map_err(|e| format!("failed to read stdout as utf8: {}", e))
}

