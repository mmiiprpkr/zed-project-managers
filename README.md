# Zed Project Manager

A standalone macOS project manager written in Rust with a native AppKit window. It shares the existing project registry with the CLI.

## Launch from the command line

From this repository, install the GUI command

```sh
cargo install --path . --bin zed-project --force
zed-project
```

Ensure `~/.cargo/bin` is on your PATH.

## Build and open the app

Install Rust and the Xcode command-line tools. From this repository run

```sh
./scripts/build-macos-app.sh
open "target/Zed Project Manager.app"
```

You can move the built app to Applications and launch it from Finder or Spotlight. Rebuild after changing the source.

## Using the window

- **Scan folder** finds Git repositories up to four levels deep.
- **Add folder** saves any project folder.
- Search by project name or path.
- Select a row and click the primary open button, or double-click the row. The default is Zed.
- **⌘O** or the ellipsis opens the alternatives menu. Choose Zed, VS Code, or Terminal. Use **Default Open App** in that menu to change the primary opener.
- **Rescan** searches your previously scanned folders for new Git projects.
- **Remove** deletes the saved entry and keeps the folder on disk.

Zed must be installed. The app looks for the Zed CLI in standard installation locations and on PATH. If it cannot find it, install the command-line launcher from Zed's command palette.

The registry lives at `~/.local/share/zed-projects/projects.registry`. Scans recognize Git directories and linked worktrees, skip duplicates, and avoid hidden directories, symlinks, and common build directories.

## CLI and Zed tasks

The optional Rust CLI and Zed task integration remain available. Install with

```sh
cargo install --path . --bin zed-projects --force
```

Merge `scripts/zed-global-tasks.json` into Zed's global tasks for task-picker access. The repository also contains local tasks in `.zed/tasks.json`.

Run `cargo test` for the Rust tests. The GUI currently targets macOS. The earlier VS Code integration remains in `extension/` and `package.json`.
