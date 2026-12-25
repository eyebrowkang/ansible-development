# Changelog

## v1.5.0

### Summary

uv 0.13 → 0.14，Debian 13-slim 和 docker 29-cli 换成新的 digest（docker 29.10.1 → 29.10.2）。镜像里的 Python 不变（3.14.6 和 3.9.25）。

从这一版起，镜像用 OIDC 推送，不再需要 `REGISTRY_TOKEN`；镜像名和 tag 的规则不变。

### Upgrade Notes

各仓库的 `builder_tag` 记录在 `.copier-answers.yml` 里，`copier update` 不会自己改，要带上 `-d builder_tag=v1.5.0`。

uv 0.14 不会把 `uv.lock` 改回更旧的格式。本机的 uv 比镜像里的新时，先升级镜像再提交新格式的 `uv.lock`；`uv sync --locked` 不受影响。

### Changes

#### Build and CI

- **test-template**: Test a candidate builder image before its builder/v* tag (86e2f6ec)
- **images**: Update docker:29-cli docker digest to 7033d6e (e547ca3c)
- **images**: Update ghcr.io/astral-sh/uv:0.13 docker digest to 9e1afff (4becf89f)
- Release through Release PRs, push the builder images with OIDC (577d7ec5)
- **images**: Update debian:13-slim docker digest to faa19aa (#65) (8efb0673)
- **images**: Update docker:29-cli docker digest to cc8dfc3 (#66) (c176d94a)
- **images**: Update ghcr.io/astral-sh/uv docker tag to v0.14 (#69) (ef77c173)
