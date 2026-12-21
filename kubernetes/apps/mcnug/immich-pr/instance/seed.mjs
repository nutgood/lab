// Seeds a fresh immich-pr instance: makes the first admin (the pocket-id
// admin's email, so their pocket-id login links to it), then uploads the
// shared test photos into that account with the immich CLI, one album per
// folder. Safe to rerun: the admin is only created once and the CLI skips
// photos already uploaded.
// Keep dollar signs out of this file: flux substitutes variables in everything
// it applies.
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';

const server = 'http://immich:2283/api';
const images = '/test-images';
const email = process.env.SEED_ADMIN_EMAIL;
const password = process.env.SEED_ADMIN_PASSWORD;
const sleep = (s) => new Promise((r) => setTimeout(r, s * 1000));

async function api(method, path, body, token) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.authorization = 'Bearer ' + token;
  const res = await fetch(server + path, { method, headers, body: body && JSON.stringify(body) });
  if (!res.ok) throw new Error(method + ' ' + path + ': ' + res.status + ' ' + (await res.text()));
  return res.status === 204 ? null : res.json();
}

for (;;) {
  try {
    await api('GET', '/server/ping');
    break;
  } catch {
    console.log('waiting for immich');
    await sleep(10);
  }
}

const { isInitialized } = await api('GET', '/server/config');
if (!isInitialized) {
  console.log('creating the admin');
  await api('POST', '/auth/admin-sign-up', { email, password, name: 'Admin' });
}
const { accessToken } = await api('POST', '/auth/login', { email, password });
const { secret } = await api('POST', '/api-keys', { name: 'seed', permissions: ['all'] }, accessToken);

while (!existsSync(images + '/.complete')) {
  console.log('waiting for the test images (immich-pr/test-images job)');
  await sleep(60);
}

const cli = spawnSync(
  'node',
  ['/usr/src/app/packages/cli/dist', 'upload', '--recursive', '--album', '--concurrency', '4', images],
  { stdio: 'inherit', env: { ...process.env, IMMICH_INSTANCE_URL: server, IMMICH_API_KEY: secret } },
);
process.exit(cli.status ?? 1);
