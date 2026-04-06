#!/opt/homebrew/bin/node
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import os from 'node:os';

const script = path.join(process.cwd(), 'scripts', 'codexzh_router.mjs');
const env = { ...process.env, CODEX_HOME: process.env.CODEX_HOME || path.join(os.homedir(), '.codex') };
const result = spawnSync('/opt/homebrew/bin/node', [script, '--reset-primary'], { env, stdio: 'inherit' });
process.exit(result.status ?? 1);
