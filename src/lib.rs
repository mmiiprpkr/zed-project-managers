use std::{
    fs,
    path::{Path, PathBuf},
};

#[derive(Clone, Debug, PartialEq)]
pub struct Project {
    pub name: String,
    pub path: String,
}

fn encode(s: &str) -> String {
    s.as_bytes().iter().map(|b| format!("{b:02x}")).collect()
}

fn decode(s: &str) -> Result<String, String> {
    if !s.is_ascii() || s.len() % 2 != 0 {
        return Err("invalid registry".into());
    }
    let bytes: Result<Vec<u8>, _> = (0..s.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&s[i..i + 2], 16))
        .collect();
    String::from_utf8(bytes.map_err(|_| "invalid registry")?).map_err(|_| "invalid registry".into())
}

fn json_string(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            c if c < ' ' => out.push_str(&format!("\\u{:04x}", c as u32)),
            _ => out.push(c),
        }
    }
    out.push('"');
    out
}

pub fn load(file: &Path) -> Result<Vec<Project>, String> {
    if !file.exists() {
        return Ok(Vec::new());
    }
    let contents = fs::read_to_string(file).map_err(|e| e.to_string())?;
    contents
        .lines()
        .map(|line| {
            let (name, path) = line.split_once('\t').ok_or("invalid registry")?;
            Ok(Project {
                name: decode(name)?,
                path: decode(path)?,
            })
        })
        .collect()
}

fn save(file: &Path, projects: &[Project]) -> Result<(), String> {
    if let Some(parent) = file.parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    let contents: String = projects
        .iter()
        .map(|p| format!("{}\t{}\n", encode(&p.name), encode(&p.path)))
        .collect();
    let temporary = file.with_extension(format!("{}.tmp", std::process::id()));
    fs::write(&temporary, contents).map_err(|e| e.to_string())?;
    fs::rename(&temporary, file).map_err(|e| e.to_string())
}

/// Discover working trees, including linked worktrees whose .git is a file.
pub fn scan(registry: &Path, root: &Path, max_depth: usize) -> Result<usize, String> {
    let root = root.canonicalize().map_err(|e| e.to_string())?;
    if !root.is_dir() {
        return Err("scan root must be a directory".into());
    }
    let mut projects = load(registry)?;
    let mut pending = vec![(root, 0usize)];
    let mut added = 0;
    while let Some((dir, depth)) = pending.pop() {
        let marker = dir.join(".git");
        if marker.is_dir() || marker.is_file() {
            let path = dir.to_string_lossy().into_owned();
            if !projects.iter().any(|p| p.path == path) {
                let name = dir
                    .file_name()
                    .unwrap_or_default()
                    .to_string_lossy()
                    .into_owned();
                projects.push(Project { name, path });
                added += 1;
            }
        }
        if depth >= max_depth {
            continue;
        }
        let entries = match fs::read_dir(&dir) {
            Ok(entries) => entries,
            Err(e) if depth == 0 => return Err(e.to_string()),
            Err(_) => continue,
        };
        for entry in entries.flatten() {
            let name = entry.file_name();
            let name = name.to_string_lossy();
            if name.starts_with('.')
                || matches!(
                    name.as_ref(),
                    "node_modules" | "target" | "vendor" | "dist" | "build"
                )
            {
                continue;
            }
            // Do not follow symlinks into unrelated trees or cycles.
            if entry.file_type().map(|t| t.is_dir()).unwrap_or(false) {
                pending.push((entry.path(), depth + 1));
            }
        }
    }
    if added > 0 {
        save(registry, &projects)?;
    }
    Ok(added)
}

pub fn scan_and_remember(registry: &Path, root: &Path) -> Result<usize, String> {
    let root = root.canonicalize().map_err(|e| e.to_string())?;
    let roots_file = registry.with_extension("roots");
    let mut roots = load_roots(&roots_file)?;
    let added = scan(registry, &root, 4)?;
    let root = root.to_string_lossy().into_owned();
    if !roots.contains(&root) {
        roots.push(root);
        let contents: String = roots.iter().map(|r| format!("{}\n", encode(r))).collect();
        if let Some(parent) = roots_file.parent() {
            fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        fs::write(roots_file, contents).map_err(|e| e.to_string())?;
    }
    Ok(added)
}

fn load_roots(file: &Path) -> Result<Vec<String>, String> {
    if !file.exists() {
        return Ok(Vec::new());
    }
    fs::read_to_string(file)
        .map_err(|e| e.to_string())?
        .lines()
        .map(decode)
        .collect()
}

pub fn rescan(registry: &Path) -> Result<usize, String> {
    let roots = load_roots(&registry.with_extension("roots"))?;
    if roots.is_empty() {
        return Err("Scan a folder first to remember where to look for projects.".into());
    }
    let mut added = 0;
    for root in roots {
        added += scan(registry, Path::new(&root), 4)
            .map_err(|e| format!("Could not scan {root}: {e}"))?;
    }
    Ok(added)
}

pub fn run(args: &[String]) -> Result<String, String> {
    let file = PathBuf::from(args.first().ok_or("missing registry path")?);
    let mut projects = load(&file)?;
    match args.get(1).map(String::as_str) {
        Some("list") => {}
        Some("add") => {
            let path = Path::new(args.get(2).ok_or("missing project path")?)
                .canonicalize()
                .map_err(|e| e.to_string())?;
            if !path.is_dir() {
                return Err("project must be a directory".into());
            }
            let name = args
                .get(3)
                .filter(|s| !s.trim().is_empty())
                .cloned()
                .unwrap_or_else(|| {
                    path.file_name()
                        .unwrap_or_default()
                        .to_string_lossy()
                        .into_owned()
                });
            let path = path.to_string_lossy().into_owned();
            if projects.iter().any(|p| p.path == path) {
                return Err("project already exists".into());
            }
            projects.push(Project { name, path });
            save(&file, &projects)?;
        }
        Some("remove") => {
            let path = args.get(2).ok_or("missing project path")?;
            let before = projects.len();
            projects.retain(|p| &p.path != path);
            if projects.len() == before {
                return Err("project not found".into());
            }
            save(&file, &projects)?;
        }
        _ => return Err("unknown command".into()),
    }
    Ok(format!(
        "[{}]",
        projects
            .iter()
            .map(|p| format!(
                "{{\"name\":{},\"path\":{}}}",
                json_string(&p.name),
                json_string(&p.path)
            ))
            .collect::<Vec<_>>()
            .join(",")
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rescans_remembered_folders() {
        let dir = std::env::temp_dir().join(format!("project-rescan-test-{}", std::process::id()));
        let root = dir.join("repos");
        let registry = dir.join("data/projects.registry");
        fs::create_dir_all(&root).unwrap();
        assert_eq!(scan_and_remember(&registry, &root).unwrap(), 0);
        fs::create_dir_all(root.join("new-project/.git")).unwrap();
        assert_eq!(rescan(&registry).unwrap(), 1);
        assert_eq!(rescan(&registry).unwrap(), 0);
        fs::remove_dir_all(dir).unwrap();
    }
    #[test]
    fn scans_git_directories_and_worktrees_without_duplicates() {
        let dir = std::env::temp_dir().join(format!("project-scan-test-{}", std::process::id()));
        fs::create_dir_all(dir.join("group/repo/.git")).unwrap();
        fs::create_dir_all(dir.join("worktree")).unwrap();
        fs::write(dir.join("worktree/.git"), "gitdir: elsewhere").unwrap();
        fs::create_dir_all(dir.join("node_modules/ignored/.git")).unwrap();
        let registry = dir.join("registry");
        assert_eq!(scan(&registry, &dir, 1).unwrap(), 1);
        assert_eq!(scan(&registry, &dir, 4).unwrap(), 1);
        assert_eq!(scan(&registry, &dir, 4).unwrap(), 0);
        assert_eq!(load(&registry).unwrap().len(), 2);
        fs::remove_dir_all(dir).unwrap();
    }
    #[test]
    fn encoding_round_trip() {
        let value = "hello\t世界\n\"";
        assert_eq!(decode(&encode(value)).unwrap(), value);
        assert!(decode("xyz").is_err());
    }
    #[test]
    fn json_escaping() {
        assert_eq!(json_string("a\"\\\n"), "\"a\\\"\\\\\\u000a\"");
    }
    #[test]
    fn registry_lifecycle() {
        let dir = std::env::temp_dir().join(format!("project-manager-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let file = dir.join("registry");
        let args = |command: &str, path: &str| {
            vec![
                file.to_string_lossy().into_owned(),
                command.into(),
                path.into(),
            ]
        };
        let folder = dir.to_string_lossy();
        assert_eq!(run(&args("list", "")).unwrap(), "[]");
        assert!(run(&args("add", &folder)).is_ok());
        assert!(run(&args("add", &folder)).is_err());
        let stored = load(&file).unwrap();
        assert!(run(&args("remove", &stored[0].path)).is_ok());
        assert_eq!(run(&args("list", "")).unwrap(), "[]");
        fs::remove_dir_all(dir).unwrap();
    }
}
