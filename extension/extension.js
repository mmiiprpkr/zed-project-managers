const vscode = require('vscode');
const path = require('node:path');
const { execFile } = require('node:child_process');
const { promisify } = require('node:util');
const execute = promisify(execFile);

function activate(context) {
  const binary = path.join(context.extensionPath, 'bin',
    'project-manager-core' + (process.platform === 'win32' ? '.exe' : ''));
  const registry = path.join(context.globalStorageUri.fsPath, 'projects.registry');
  async function core(...args) {
    const { stdout } = await execute(binary, [registry, ...args]);
    return JSON.parse(stdout);
  }
  const changes = new vscode.EventEmitter();
  context.subscriptions.push(changes);
  const provider = {
    onDidChangeTreeData: changes.event,
    getChildren: () => core('list'),
    getTreeItem(project) {
      const item = new vscode.TreeItem(project.name);
      item.description = project.path;
      item.tooltip = project.path;
      item.contextValue = 'project';
      item.command = { command: 'rustProjects.open', title: 'Open Project', arguments: [project] };
      return item;
    }
  };
  context.subscriptions.push(vscode.window.registerTreeDataProvider('rustProjects', provider));
  function register(name, fn) {
    context.subscriptions.push(vscode.commands.registerCommand('rustProjects.' + name, async (...args) => {
      try { await fn(...args); }
      catch (error) { vscode.window.showErrorMessage(error.stderr?.trim() || error.message); }
    }));
  }
  async function add(uri) {
    if (!uri) return;
    await core('add', uri.fsPath);
    changes.fire();
  }
  register('add', async () => {
    const folders = await vscode.window.showOpenDialog({ canSelectFolders: true, canSelectFiles: false, canSelectMany: false });
    await add(folders?.[0]);
  });
  register('current', async () => {
    const folders = vscode.workspace.workspaceFolders;
    if (!folders?.length) { vscode.window.showInformationMessage('Open a folder first.'); return; }
    const folder = folders.length === 1 ? folders[0] : await vscode.window.showWorkspaceFolderPick();
    await add(folder?.uri);
  });
  async function select(project) {
    if (project?.path) return project;
    const projects = await core('list');
    const choice = await vscode.window.showQuickPick(projects.map(p => ({ label: p.name, description: p.path, project: p })));
    return choice?.project;
  }
  register('open', async project => {
    const selected = await select(project);
    if (selected) await vscode.commands.executeCommand('vscode.openFolder', vscode.Uri.file(selected.path), false);
  });
  register('remove', async project => {
    const selected = await select(project);
    if (!selected) return;
    const answer = await vscode.window.showWarningMessage('Remove ' + selected.name + ' from the project list?', { modal: true }, 'Remove');
    if (answer !== 'Remove') return;
    await core('remove', selected.path);
    changes.fire();
  });
  register('refresh', () => changes.fire());
}
module.exports = { activate };
