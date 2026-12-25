# CI builder images

Pre-baked toolchain images so CI jobs don't reinstall dependencies every run.
Built and pushed by [`../../.forgejo/workflows/image.yml`](../../.forgejo/workflows/image.yml).

| Image | Dockerfile | Used by | Contents |
|-------|-----------|---------|----------|
| `ansible-builder` | `Dockerfile` | Forgejo lint + docker molecule jobs | uv + Python 3.15, 3.14 and 3.9 + docker client + git + make + node + jq + shellcheck |
| `ansible-builder-vagrant` | `Dockerfile.vagrant` | every role's (containerized) vagrant job + scaffold `smoke-role-vagrant` | the above + Vagrant + QEMU + libvirt + dnsmasq/iptables + tini + build deps |

`node` is included because `actions/checkout` (and other JS actions) need it in the job container.
The generated roles' vagrant CI job runs **containerized** in `ansible-builder-vagrant` by
default, so this image is **required** for the vagrant track (not optional). It bakes the
libvirt-in-container bits: `dnsmasq-base`/`iptables`, a relaxed `/etc/libvirt/qemu.conf`
(cgroups/namespaces/AppArmor off), and `tini` (PID-1 reaper for the qemu teardown). Privilege
and `/dev/kvm` come from the runner config — Forgejo's `container.options` can't grant them.
Host-mode is the alternative. See `../../docs/ci-overview.md`.

## Tags

`image.yml` builds each image into the runner's Docker daemon, smoke-tests it, then pushes that same
image. A push to `main` that changes the Dockerfiles or the workflow tags:

- `latest` (moving)
- `sha-<short>` — **immutable**; pin this in your roles' `builder_tag`: a moving `:latest`
  changes under the same commit, and goes stale on a runner with `force_pull: false`. The Dockerfiles pin their base
  images by `@sha256` digest (+ a fixed `uv python` patch), so the same `sha-<short>` rebuilds
  reproducibly — the tag locks the recipe, the digests lock the product.

The registry host is derived from the instance URL (`GITHUB_SERVER_URL`), not hardcoded; images push
to `<host>/<owner>/ansible-builder[-vagrant]`.

## Releasing a versioned image

A push to `main` gives the moving `latest` + immutable `sha-<short>` (dev). For a stable, readable
tag to pin in `builder_tag`, release a version on the images' own cadence, through a Release PR:

1. Dispatch `test-template` with the candidate's `sha-<short>` as `builder_tag`.
2. Actions → **release-prepare** → Run workflow with `builder/v1.5.0`.
3. In the PR it opens, write Summary and Upgrade Notes in [`CHANGELOG.md`](CHANGELOG.md), then merge.

The merge is tagged `builder/v1.5.0`; `image.yml` pushes `v1.5.0` (never overwritten) + `sha-<short>`,
and `release.yml` creates the Forgejo release. Then set `v1.5.0` as `builder_tag`.

## Forgejo settings

- `vars.PUBLISH_OIDC_AUDIENCE` (user-level) — audience of the integration that pushes packages. No
  registry secret is stored. The integration accepts `main` and version tags only, so other branches
  and PRs build and test without pushing.

## Build locally

```bash
docker build -f images/builder/Dockerfile         -t ansible-builder:dev         images/builder
docker build -f images/builder/Dockerfile.vagrant -t ansible-builder-vagrant:dev images/builder
```
