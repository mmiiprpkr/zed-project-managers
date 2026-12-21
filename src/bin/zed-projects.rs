use project_manager_core::run;
use std::{
    env, fs,
    io::{self, Write},
    path::PathBuf,
    process::Command,
};

fn registry() -> Result<PathBuf, String> {
    let home = env::var_os("HOME")
        .or_else(|| env::var_os("USERPROFILE"))
        .ok_or("Cannot locate home directory")?;
    Ok(PathBuf::from(home).join(".local/share/zed-projects/projects.registry"))
}

fn core(command: &str, value: Option<&str>) -> Result<String, String> {
    let mut args = vec![registry()?.to_string_lossy().into_owned(), command.into()];
    if let Some(value) = value {
        args.push(value.into());
    }
    run(&args)
}

fn projects() -> Result<Vec<(String, String)>, String> {
    let file = registry()?;
    // The core validates the registry before the picker reads its entries.
    core("list", None)?;
    if !file.exists() {
        return Ok(Vec::new());
    }
    fn decode(s: &str) -> Result<String, String> {
        if !s.is_ascii() || s.len() % 2 != 0 {
            return Err("Invalid registry".into());
        }
        let bytes: Result<Vec<_>, _> = (0..s.len())
            .step_by(2)
            .map(|i| u8::from_str_radix(&s[i..i + 2], 16))
            .collect();
        String::from_utf8(bytes.map_err(|_| "Invalid registry")?)
            .map_err(|_| "Invalid registry".into())
    }
    fs::read_to_string(file)
        .map_err(|e| e.to_string())?
        .lines()
        .map(|line| {
            let (name, path) = line.split_once('\t').ok_or("Invalid registry")?;
            Ok((decode(name)?, decode(path)?))
        })
        .collect()
}

fn pick() -> Result<Option<String>, String> {
    let entries = projects()?;
    if entries.is_empty() {
        println!("No saved projects. Run the save task first.");
        return Ok(None);
    }
    for (i, (name, path)) in entries.iter().enumerate() {
        println!("{}. {}  {}", i + 1, name, path);
    }
    print!("Project number (Enter to cancel): ");
    io::stdout().flush().map_err(|e| e.to_string())?;
    let mut input = String::new();
    io::stdin()
        .read_line(&mut input)
        .map_err(|e| e.to_string())?;
    if input.trim().is_empty() {
        return Ok(None);
    }
    let index = input
        .trim()
        .parse::<usize>()
        .map_err(|_| "Enter a project number")?;
    Ok(Some(
        entries
            .get(index.wrapping_sub(1))
            .ok_or("Invalid project number")?
            .1
            .clone(),
    ))
}

fn main_result() -> Result<(), String> {
    let mut args = env::args().skip(1);
    match args.next().as_deref() {
        Some("scan") => {
            let root = args
                .next()
                .ok_or("Usage: zed-projects scan <folder> [depth]")?;
            let depth = args
                .next()
                .map(|s| s.parse::<usize>())
                .transpose()
                .map_err(|_| "Depth must be a non-negative integer")?
                .unwrap_or(4);
            let added = project_manager_core::scan(&registry()?, &PathBuf::from(root), depth)?;
            println!("Added {added} Git projects.");
        }
        Some("save") => {
            let path = args.next().ok_or("Usage: zed-projects save <folder>")?;
            core("add", Some(&path))?;
            println!("Project saved.");
        }
        Some("list") => {
            for (name, path) in projects()? {
                println!("{name}  {path}");
            }
        }
        Some("open") => {
            if let Some(path) = pick()? {
                if !PathBuf::from(&path).is_dir() {
                    return Err("Project folder no longer exists".into());
                }
                let status = Command::new("zed").arg(&path).status().map_err(|e| {
                    format!("Cannot run zed CLI: {e}. Install the Zed CLI on PATH.")
                })?;
                if !status.success() {
                    return Err(format!("zed exited with {status}"));
                }
            }
        }
        Some("remove") => {
            if let Some(path) = pick()? {
                core("remove", Some(&path))?;
                println!("Project removed from the list.");
            }
        }
        _ => {
            return Err(
                "Usage: zed-projects scan <folder> [depth] | save <folder> | list | open | remove"
                    .into(),
            )
        }
    }
    Ok(())
}

fn main() {
    if let Err(error) = main_result() {
        eprintln!("{error}");
        std::process::exit(1);
    }
}
