#[cfg(target_os = "macos")]
mod app {
    use project_manager_core::{load, rescan, run, scan_and_remember, Project};
    use std::{
        cell::RefCell,
        env,
        ffi::{c_char, CStr, CString},
        path::PathBuf,
        process::Command,
    };

    thread_local! { static PROJECTS: RefCell<Vec<Project>> = const { RefCell::new(Vec::new()) }; }

    #[no_mangle]
    pub unsafe extern "C" fn pm_icon_data(length: *mut usize) -> *const u8 {
        static ICON: &[u8] = include_bytes!("../../native/AppIcon.icns");
        if !length.is_null() {
            *length = ICON.len();
        }
        ICON.as_ptr()
    }

    fn registry() -> Result<PathBuf, String> {
        let home = env::var_os("HOME").ok_or("Cannot locate home directory")?;
        Ok(PathBuf::from(home).join(".local/share/zed-projects/projects.registry"))
    }
    fn zed_launcher() -> Result<PathBuf, String> {
        let mut candidates = Vec::new();
        if let Some(path) = env::var_os("PATH") {
            candidates.extend(env::split_paths(&path).map(|dir| dir.join("zed")));
        }
        candidates.extend([
            PathBuf::from("/usr/local/bin/zed"),
            PathBuf::from("/opt/homebrew/bin/zed"),
            PathBuf::from("/Applications/Zed.app/Contents/MacOS/cli"),
            PathBuf::from("/Applications/Zed Preview.app/Contents/MacOS/cli"),
        ]);
        candidates.into_iter().find(|p| p.is_file())
            .ok_or_else(|| "Zed CLI not found. Install the Zed command-line launcher from Zed's command palette.".into())
    }
    fn string(s: &str) -> *mut c_char {
        CString::new(s.replace('\0', " ")).unwrap().into_raw()
    }
    unsafe fn input(p: *const c_char) -> Result<String, String> {
        if p.is_null() {
            return Err("Missing path".into());
        }
        CStr::from_ptr(p)
            .to_str()
            .map(str::to_owned)
            .map_err(|e| e.to_string())
    }
    fn result(r: Result<(), String>) -> *mut c_char {
        match r {
            Ok(()) => std::ptr::null_mut(),
            Err(e) => string(&e),
        }
    }
    #[no_mangle]
    pub unsafe extern "C" fn pm_free(p: *mut c_char) {
        if !p.is_null() {
            drop(CString::from_raw(p));
        }
    }
    #[no_mangle]
    pub extern "C" fn pm_refresh() -> *mut c_char {
        result((|| {
            let mut projects = load(&registry()?)?;
            projects.sort_by_key(|p| p.name.to_lowercase());
            PROJECTS.with(|p| *p.borrow_mut() = projects);
            Ok(())
        })())
    }
    #[no_mangle]
    pub extern "C" fn pm_count() -> usize {
        PROJECTS.with(|p| p.borrow().len())
    }
    #[no_mangle]
    pub extern "C" fn pm_field(index: usize, field: i32) -> *mut c_char {
        PROJECTS.with(|p| {
            p.borrow()
                .get(index)
                .map(|project| {
                    string(if field == 0 {
                        &project.name
                    } else {
                        &project.path
                    })
                })
                .unwrap_or(std::ptr::null_mut())
        })
    }
    #[no_mangle]
    pub unsafe extern "C" fn pm_action(action: i32, path: *const c_char) -> *mut c_char {
        result((|| {
            let path = input(path)?;
            let file = registry()?;
            match action {
                0 | 2 => {
                    let command = if action == 0 { "add" } else { "remove" };
                    run(&[file.to_string_lossy().into_owned(), command.into(), path])?;
                }
                1 => {
                    scan_and_remember(&file, &PathBuf::from(path))?;
                }
                4 => {
                    rescan(&file)?;
                }
                3 => {
                    if !PathBuf::from(&path).is_dir() {
                        return Err("Project folder no longer exists".into());
                    }
                    let status = Command::new(zed_launcher()?)
                        .arg(path)
                        .status()
                        .map_err(|e| {
                            format!(
                            "Could not launch Zed. Install its CLI and ensure zed is on PATH. {e}"
                        )
                        })?;
                    if !status.success() {
                        return Err(format!("Zed exited with {status}"));
                    }
                }
                5 | 6 => {
                    if !PathBuf::from(&path).is_dir() {
                        return Err("Project folder no longer exists".into());
                    }
                    let app = if action == 5 {
                        "Visual Studio Code"
                    } else {
                        "Terminal"
                    };
                    let status = Command::new("/usr/bin/open")
                        .args(["-a", app, &path])
                        .status()
                        .map_err(|e| e.to_string())?;
                    if !status.success() {
                        return Err(format!("Could not open {app}. Make sure it is installed."));
                    }
                }
                _ => return Err("Unknown action".into()),
            }
            Ok(())
        })())
    }
    extern "C" {
        fn pm_gui_run();
    }
    pub fn main() {
        unsafe {
            pm_gui_run();
        }
    }
}
#[cfg(target_os = "macos")]
fn main() {
    app::main();
}
#[cfg(not(target_os = "macos"))]
fn main() {
    eprintln!("The standalone GUI currently supports macOS only.");
    std::process::exit(1);
}
