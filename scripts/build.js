const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
execFileSync('cargo', ['build', '--release'], { stdio: 'inherit' });
const name = 'project-manager-core' + (process.platform === 'win32' ? '.exe' : '');
fs.mkdirSync('bin', { recursive: true });
fs.copyFileSync(path.join('target', 'release', name), path.join('bin', name));
