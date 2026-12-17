# Shift-right secrets — image-only leak

Analog to the [JFrog PyPI / Docker Hub incident](https://jfrog.com/blog/leaked-pypi-secret-token-revealed-in-binary-preventing-suppy-chain-attack/): a **GitHub token exists only inside the built image**, not in the source tree the IDE scans.

## What this demo does

| Location | Content |
|----------|---------|
| **`src/config.js`** (source / IDE) | AWS, Slack, Stripe URL, DB password — **no GitHub token** |
| **`lib/runtime/embedded-auth.cfg`** (image only) | `GITHUB_TOKEN=ghp_…` |
| **`lib/runtime/stale-deploy.compiled`** (image only) | Binary blob with `Bearer ghp_…` |
| **`deploy/github-token.env`** (image only) | `GITHUB_TOKEN=ghp_…` |

The files are generated during `docker build` by `scripts/write-stale-build-cache.js` (see the `image-only-secrets` stage in the `Dockerfile`). `lib/runtime/` and `deploy/` are git-ignored and removed before source scans. The token is a synthetic, checksum-valid value — it is not a real credential.

## Show it

```bash
./demo-docker.sh              # menu: build, scan, push
./demo-secrets-contrast.sh    # side-by-side source vs container
```

| Scan | GitHub token |
|------|--------------|
| `jf audit --npm --secrets` | **Not found** |
| `jf docker scan --secrets` | **Found** under `/app/lib/runtime/` |

Talk track: *source scanners see the repo; container scanning sees build artifacts and runtime files you still ship.*
