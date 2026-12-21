use std::{env, path::PathBuf, process::Command};

fn main() {
    println!("cargo:rerun-if-changed=native/gui.m");
    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("macos") {
        return;
    }
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let object = out.join("gui.o");
    let archive = out.join("libproject_gui.a");
    let status = Command::new("clang")
        .args(["-fobjc-arc", "-c", "native/gui.m", "-o"])
        .arg(&object)
        .status()
        .expect("clang is required for the macOS GUI");
    assert!(status.success(), "Failed to compile AppKit interface");
    let status = Command::new("ar")
        .arg("crs")
        .arg(&archive)
        .arg(&object)
        .status()
        .unwrap();
    assert!(status.success());
    println!("cargo:rustc-link-search=native={}", out.display());
    println!("cargo:rustc-link-lib=static=project_gui");
    println!("cargo:rustc-link-lib=framework=AppKit");
    println!("cargo:rustc-link-lib=framework=Foundation");
}
