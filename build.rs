fn main() {
    // Build scripts are compiled for the host, so check the *target* OS via
    // Cargo's env var rather than #[cfg]; otherwise cross-compiling would get
    // the wrong link flags.
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("macos") {
        // Lua symbols come from the host process (Neovim) at load time.
        println!("cargo::rustc-link-arg=-undefined");
        println!("cargo::rustc-link-arg=dynamic_lookup");
    }
}
