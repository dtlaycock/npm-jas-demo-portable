# JFrog Advanced Security — npm demo (portable)

A small, **intentionally vulnerable** Node.js app for trying JFrog Advanced Security (JAS) against **your own JFrog instance and repositories**: SCA, Contextual Analysis, SAST, Secrets and IaC scanning — from VS Code, the CLI, or on a container image.

Everything is self-contained. You need Node, the JFrog CLI, and (optionally) Docker — nothing else.

> **Safety:** the code contains deliberately vulnerable dependencies, insecure code and fake secrets. Use it for scanning only. Never deploy it or copy its code into a real application.

## Prerequisites

| Need | Why |
|------|-----|
| A JFrog Platform instance with **Xray** and **Advanced Security** (JAS) | the scanners |
| An **npm repository** (virtual or remote proxying `registry.npmjs.org`) | resolves dependencies |
| A **Docker repository** you can deploy to *(optional)* | the container part of the demo |
| [JFrog CLI](https://jfrog.com/getcli/) (`jf`) | runs the scans |
| Node.js 18+ and npm | installs dependencies |
| Docker *(optional)* | builds and scans the image |
| [JFrog VS Code extension](https://marketplace.visualstudio.com/items?itemName=JFrog.jfrog-vscode-extension) *(optional)* | the IDE walkthrough |

## Quick start

```bash
# 1. Point the demo at your instance and repositories
cp demo.env.example demo.env
#    edit demo.env: NPM_REPO, DOCKER_REPO, and how you authenticate (see below)

# 2. Check connectivity, bind the project to your npm repo, install dependencies
./setup.sh

# 3. Try it
code .                 # VS Code → JFrog tab → sign in → Scan   (IDE-WALKTHROUGH.md)
./demo-source.sh       # menu: pick SCA, SAST, Secrets or IaC (or all)
./demo-docker.sh       # menu: build, scan and push the container image
```

## Configuration (`demo.env`)

| Setting | What to put there |
|---------|-------------------|
| `JF_SERVER_ID` | ID of a JFrog CLI server you already configured (`jf c show`). Empty = your default server. |
| `JFROG_URL` | Platform URL, e.g. `https://acme.jfrog.io`. Only needed if the scripts should register the server for you. |
| `NPM_REPO` | Your npm repository key. |
| `DOCKER_REPO` | Your Docker repository key (container demo only). |
| `IMAGE_NAME`, `IMAGE_TAG` | Image name/tag. Defaults: `jas-npm-demo`, `1.0.0`. |
| `DOCKER_REGISTRY_HOST` | Registry host if it differs from your platform host. |
| `DOCKER_IMAGE` | Full image reference — overrides everything above. Use for the Docker *subdomain* access method, e.g. `my-docker-local.acme.jfrog.io/jas-npm-demo:1.0.0`. |
| `JF_PROJECT` | Optional JFrog Project key so Xray evaluates policy violations for it. |
| `DOCKER_CA_CERT_FILE` | Optional: your organization's root CA (PEM) if your network inspects TLS and `docker build` fails with `UNABLE_TO_GET_ISSUER_CERT_LOCALLY`. |
| `DOCKER_NPM_REGISTRY`, `DOCKER_NPMRC_FILE` | Optional: make `docker build` fetch npm packages from your Artifactory instead of the public registry. |
| `DOCKER_DEPS_FROM_HOST` | Optional: set to `1` to copy the `node_modules` from `./setup.sh` into the image instead of running `npm ci` inside the build. |

The resulting image reference is `<registry host>/<DOCKER_REPO>/<IMAGE_NAME>:<IMAGE_TAG>`.

### Authentication

Pick whichever fits how you already work with JFrog:

* **Already use the JFrog CLI?** Set `JF_SERVER_ID` to your existing server ID (or leave it empty to use the default). Nothing else is needed.
* **New to it?** Run `jf c add` (or `jf login`) once, or let the scripts do it:

  ```bash
  export JFROG_ACCESS_TOKEN=<your access token>     # keep it in your shell, not in files
  # demo.env: JFROG_URL=https://acme.jfrog.io
  ./setup.sh
  ```

No script writes credentials into this folder. `setup.sh` creates `.jfrog/projects/npm.yaml`, which contains only the repo key and server ID.

For container pushes, Docker itself must be logged in to the registry: `docker login <registry host>`.

## What each file triggers

| File | JAS feature | What you should see |
|------|-------------|---------------------|
| `package.json` | SCA | `lodash@4.17.20` and `axios@0.21.1` CVEs in the dependency tree |
| `src/app.js` | Contextual Analysis + **SAST** | Express routes with path traversal, eval, command injection, SSRF, template injection and XSS; axios SSRF CVE marked *Applicable* |
| `src/config.js` | Secrets (source) | AWS key, Slack token, Stripe URL credentials, DB password — **no GitHub token** |
| `lib/runtime/*`, `deploy/*` *(image only)* | Secrets (container) | GitHub token that exists only inside the Docker image — see [docs/shift-right-secrets.md](docs/shift-right-secrets.md) |
| `infra/main.tf` | IaC | Public S3 ACL, `0.0.0.0/0` security group, publicly accessible RDS |

## Ways to run it

**VS Code (recommended).** Follow [IDE-WALKTHROUGH.md](IDE-WALKTHROUGH.md). Run `./setup.sh` first so `node_modules` exists; the extension needs it to build the dependency tree.

**CLI.** `./demo-source.sh` shows a menu of scans. Pick one, read the results, pick another, or `q` to quit:

```
1) sca       SCA + Contextual Analysis (lodash/axios CVEs with applicability)
2) sca-noca  SCA without Contextual Analysis (compare the noise)
3) sast      SAST (first-party code in src/app.js)
4) secrets   Secrets (src/config.js)
5) iac       IaC (infra/main.tf)
6) full      Full scan: SCA + SAST + Secrets + IaC in one run
a) all       Every step above, in order, pausing between them
```

Skip the menu by naming the scans (keys or numbers): `./demo-source.sh sast secrets`. `./demo-source.sh all` runs everything with a pause between scans, and `DEMO_NO_PAUSE=1 ./demo-source.sh` runs everything without prompts. The same arguments work through the entry point: `./demo.sh source sast`. One-shot variants:

```bash
./demo.sh audit    # SCA + Contextual Analysis + SAST + Secrets + IaC
./demo.sh sca      # SCA + Contextual Analysis only
```

Or call the JFrog CLI directly (`--fail=false` keeps the exit code at 0 so findings don't fail your shell):

```bash
jf audit --npm --sca --vuln --fail=false                            # SCA + Contextual Analysis
jf audit --npm --sca --without-contextual-analysis --vuln --fail=false   # same, without CA — compare the noise
jf audit --npm --sast --vuln --fail=false                           # SAST
jf audit --npm --secrets --vuln --fail=false                        # Secrets
jf audit --npm --secrets --validate-secrets --vuln --fail=false     # + live token validation
jf audit --npm --iac --vuln --fail=false                            # IaC
jf audit --npm --sast --vuln --format=sarif --fail=false            # SARIF output
```

`--vuln` prints the findings themselves. It matters once `JF_PROJECT` is set: `--project` switches the command to policy violations, and Xray violations only cover CVEs, licenses, and operational risk. SAST, secrets, and IaC still run, but their results are omitted unless `--vuln` is set. The closing note that those types "are NOT supported by this audit" refers to violations, and it still appears on a full scan that printed the findings above it.

Add `--server-id=<id>` if you have more than one JFrog CLI server and `--project=<key>` to evaluate a JFrog Project's policies.

**Container.** `./demo-docker.sh` offers a menu too: `build`, `secrets`, `sca`, `sca-noca` and `push` (name them directly, e.g. `./demo-docker.sh build secrets`, or use `all`). Scan steps build the image first if it isn't there yet. The build installs dependencies inside the image, so no local `node_modules` is needed, and it fails with instructions if the install doesn't complete. Scans use `jf docker scan`; `push` uses `jf docker push`. Use `SKIP_PUSH=1` to skip the push in `all` runs. Then run `./demo-secrets-contrast.sh` for the source-vs-container secrets comparison. For results in the Platform UI, make sure Xray indexes your Docker repository.

If you build for a different CPU architecture than your machine (for example Apple Silicon building for amd64 clusters), set `DOCKER_DEFAULT_PLATFORM=linux/amd64` before running.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `NPM_REPO is not set` | Edit `demo.env` — the placeholder values are rejected on purpose. |
| `Cannot reach Artifactory` | Check VPN/SSO, then `jf rt ping --server-id=<id>`. |
| `Repository '…' was not found` | Check the repo key in `demo.env`; `jf rt curl /api/repositories` lists what you can see. |
| `jf npm install` fails with 401/403 | Your user needs read access to the npm repo. Verify with `jf rt ping`; re-run `jf c add --overwrite` with a fresh token. |
| `download was blocked by jfrog packages curation service` | If you are also testing Curation you can add a waiver (run `jf ca` and type y when prompted). If you can't add a waiver you can skip setup.sh and just run `npm ci --registry=https://registry.npmjs.org/` |
| No findings / scanners missing | Confirm the instance has the Advanced Security entitlement. The first scan downloads the analyzers and can take a minute. |
| Analyzer download blocked | Allow `releases.jfrog.io`, or point the tooling at a remote repo that proxies it: `JFROG_CLI_RELEASES_REPO` for the CLI, `jfrog.externalResourcesRepository` for the VS Code extension. |
| `jf docker push` fails | `docker login <registry host>` first; check `DOCKER_REPO` / `DOCKER_IMAGE`. |
| `docker build` stops with "npm could not install the dependencies" | The build log above it usually says why. `UNABLE_TO_GET_ISSUER_CERT_LOCALLY` means your network inspects TLS: set `DOCKER_CA_CERT_FILE` to your organization's root CA in `demo.env`. If the registry is unreachable, set `DOCKER_NPM_REGISTRY` (and `DOCKER_NPMRC_FILE` for auth). Or set `DOCKER_DEPS_FROM_HOST=1` to reuse the `node_modules` from `./setup.sh`. |
| Secrets scan reports nothing | JFrog scanners skip paths containing words like `test`. Don't keep this folder under a directory such as `~/testing/` or `/tmp/my-test/`; use a neutral path like `~/jas-npm-demo-portable`. |
| Many *Not Covered* CVEs | Normal for newer CVEs — see the status table in the walkthrough. |

## Sharing or committing this folder

* `demo.env`, `.jfrog/` and `.npmrc` are git-ignored; keep it that way.
* The fake secrets are shaped like real ones on purpose. If you push this to GitHub, **secret-scanning push protection may block the push**; use a private repo and allow the findings, or keep it as a zip/internal Git host.
* Secret scanners (including yours) will flag `src/config.js` and `infra/main.tf` — that is the point.

## Layout

```
setup.sh                   check prerequisites, bind npm repo, install deps
demo.sh                    entry point (ide | source | docker | audit | sca | all)
demo-source.sh             menu of jf audit scans
demo-docker.sh             menu: build, scan, push the image
demo-secrets-contrast.sh   source vs container secrets
demo.env.example           your settings (copy to demo.env)
IDE-WALKTHROUGH.md         VS Code walkthrough
scripts/lib.sh             shared helpers
scripts/write-stale-build-cache.js   creates the image-only secrets at build time
src/  infra/  Dockerfile   the app, Terraform, and image definition
```
