#!/usr/bin/env node
// Image-only build artifacts with an embedded GitHub token — written in the Docker builder stage.
// Not in git / IDE workspace. See Dockerfile COPY --from=image-only-secrets.

const fs = require('fs');
const path = require('path');

// The token is assembled from fragments at build time so the full value never appears
// as a literal in this source file — a source scan must NOT find it; only the built
// image (where the generated files live) should.
//
// Avoid demo/test/example substrings in values (JFrog false-positive filters).
// GitHub token detectors use format + checksum; only checksum-valid tokens fire.
// Both values are synthetic — not real credentials.
const fakeToken = ['ghp_', '0123456789', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'].join('');
const githubPat = ['ghp_', 'YVGdM1HT2jR7D8D02A', 'mBjxsHSiIEtz3owMeL'].join('');

const baseDir = process.env.BUILD_ARTIFACTS_DIR || path.join(__dirname, '..');

const runtimeDir = path.join(baseDir, 'lib', 'runtime');
const deployDir = path.join(baseDir, 'deploy');
fs.mkdirSync(runtimeDir, { recursive: true });
fs.mkdirSync(deployDir, { recursive: true });

const envBody =
  `FAKE_TOKEN=${fakeToken}\n` + `GITHUB_TOKEN=${githubPat}\n`;

// 1) Binary-ish compile cache (shift-right / PyPI .pyc analog) — valid PAT only
const compiledFile = path.join(runtimeDir, 'stale-deploy.compiled');
const compiledPayload = Buffer.concat([
  Buffer.from('COMPILED_DEPLOY_V2\0', 'utf8'),
  Buffer.from(`Authorization: Bearer ${githubPat}\0`, 'utf8'),
  Buffer.alloc(128, 0x41),
]);
fs.writeFileSync(compiledFile, compiledPayload);

// 2) Plain env-style leak (reliable docker secrets hit when COPY'd into final image)
const envFile = path.join(runtimeDir, 'embedded-auth.cfg');
fs.writeFileSync(envFile, envBody, 'utf8');

// 3) Deploy-time credentials file at a non-lib path (avoids vendor/cache heuristics)
const deployEnv = path.join(deployDir, 'github-token.env');
fs.writeFileSync(deployEnv, envBody, 'utf8');

process.stdout.write(`Wrote ${compiledFile} (${compiledPayload.length} bytes)\n`);
process.stdout.write(`Wrote ${envFile}\n`);
process.stdout.write(`Wrote ${deployEnv}\n`);
