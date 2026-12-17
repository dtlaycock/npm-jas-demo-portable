# JFrog Advanced Security — VS Code walkthrough

A ~20 minute tour of the JFrog VS Code extension against your own JFrog instance. The npm app is intentionally vulnerable so every Advanced Security scanner has something to show inline.

## Before you start

1. Configure `demo.env` and run `./setup.sh` (see [README.md](README.md)). This installs `node_modules` — the extension runs `npm list` to build the dependency tree.
2. Install the **JFrog** extension (`JFrog.jfrog-vscode-extension`) — VS Code will offer it from `.vscode/extensions.json`.
3. Open the folder: `code .`
4. Connect the extension (JFrog activity bar → **Sign in**):
   * Enter your Platform URL (shown by `./setup.sh`), **or**
   * choose **JFrog CLI's connection details** if you already ran `jf c add`.
5. *(Optional)* Warm up the scanners so the first scan isn't waiting on analyzer downloads:

   ```bash
   ./demo.sh audit
   ```

You also need `jf` and `npm` on the PATH of the machine running VS Code.

---

## Walkthrough

### 1. Open the project (2 min)

A normal npm project: `package.json`, `src/`, `infra/`. The point: security findings appear where developers already work, not only in a pipeline gate.

### 2. Scan (3 min)

1. JFrog activity bar → **Local** mode (the home icon) — scans the workspace, not CI artifacts.
2. Click **Scan / Rescan** (refresh icon) in the Issues panel.
3. While it runs: the extension uses `npm list` for the dependency tree, and the Advanced Security engines run locally. SAST does not upload your source.

### 3. SCA on dependencies (3 min)

Expand **`package.json`** in the Issues tree:

| Package | What to look at |
|---------|-----------------|
| `lodash@4.17.20` | Prototype pollution (CVE-2020-8203) and others |
| `axios@0.21.1` | SSRF (CVE-2020-28168) — sets up Contextual Analysis |

Click a CVE for the **impact path**, severity and fix version. Try **Quick Fix** on a direct dependency to bump the version in `package.json`.

### 4. Contextual Analysis — which CVEs can actually hurt you (5 min)

Open an axios CVE and check **Applicability**. In `src/app.js`, `req.query.url` flows into `axios.get()` unsanitized (the `/proxy` route), so the SSRF CVE should come back **Applicable**.

| Status | Meaning | How to read it |
|--------|---------|----------------|
| **Applicable** | Contextual Analysis ran — the vulnerable code path is reachable in your code | Fix this first. |
| **Not Applicable** | Analysis ran — the CVE exists in the package but isn't exploitable here | Hygiene upgrade, not an emergency. |
| **Not Covered** | No Contextual Analysis scanner exists yet for this CVE | Xray still reports it; JFrog Research can prioritize coverage. |

Many **Not Covered** rows are normal, especially for newer CVEs. Focus on Applicable vs Not Applicable.

To see the noise reduction, compare with `jf audit --npm --sca --without-contextual-analysis --vuln --fail=false` (also in `./demo-source.sh`).

### 5. SAST — first-party code (3 min)

JFrog SAST for JavaScript traces tainted input from a web framework entry point (Express here) into dangerous sinks. Open **`src/app.js`**:

| Route | Finding theme | Sink |
|-------|---------------|------|
| `GET /file` | Path traversal | `fs.readFileSync(req.query.path)` |
| `GET /eval` | Code injection | `eval(req.query.code)` |
| `GET /grep` | Command injection | `exec('grep ' + req.query.input + …)` |
| `GET /proxy` | SSRF | `axios.get(req.query.url)` |
| `POST /render` | Template injection | `_.template(req.body.template)` |
| `GET /welcome` | XSS | HTML reflects `req.query.name` |

Click a finding to see the **data flow** from HTTP source to sink. These are issues SCA can never see, found in the same scan.

### 6. Secrets (2 min)

Open **`src/config.js`**: a Stripe URL with embedded credentials, an AWS secret key, a Slack bot token, and a DB password. There is **no GitHub token in source** — on purpose.

**Shift-right contrast** (needs Docker):

```bash
./demo-docker.sh build secrets   # build the image and scan it for secrets
./demo-secrets-contrast.sh    # source scan vs container scan
```

| Scan | GitHub token in `lib/runtime/` (image only) |
|------|---------------------------------------------|
| IDE / `jf audit` | **Not found** — the file exists only inside the image |
| `jf docker scan` | **Found** — left behind in a build cache layer |

Source scanners catch leaks in code; container scanning catches secrets left in build caches and binaries you still ship. Details: [docs/shift-right-secrets.md](docs/shift-right-secrets.md).

### 7. IaC (2 min)

Open **`infra/main.tf`**: public S3 ACL, `0.0.0.0/0` security group, publicly accessible RDS, hardcoded DB password. Same IDE experience, applied to cloud misconfiguration.

### 8. CI view and container artifact (optional, 3 min)

If you pushed the image (`./demo-docker.sh push`):

1. Switch the JFrog panel to **CI** mode.
2. Select the build named `jas-npm-demo` (or whatever you set as `BUILD_NAME`; configure `jfrog.view.ciIntegration.buildNamePattern` if needed).
3. In the Platform UI, open your Docker repo → `jas-npm-demo` → the Xray scan tab to see results on the published image.

---

## Files worth opening

| File | Scanner |
|------|---------|
| `package.json` | SCA |
| `src/app.js` | SCA + Contextual Analysis + SAST |
| `src/config.js` | Secrets |
| `infra/main.tf` | IaC |

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| No issues after scanning | Run `./setup.sh` so `node_modules` exists; confirm the JFrog panel shows you as signed in. |
| Advanced Security features missing | Confirm the Advanced Security entitlement on your instance. The first scan downloads analyzers and can take a minute. |
| Extension can't reach your instance | VPN/SSO; try the **JFrog CLI's connection details** sign-in path. |
| Analyzer download blocked | Set `jfrog.externalResourcesRepository` to a remote repo that proxies `releases.jfrog.io`. |

For verbose logs set `"jfrog.logLevel": "debug"` in `.vscode/settings.json`.

## CLI fallback

If the IDE can't connect, the same findings are available from the terminal:

```bash
./demo.sh audit
```
