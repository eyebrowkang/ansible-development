# Changelog

## v1.5.2

### Summary

修复 `ansible-builder-vagrant`：runner 所在的主机是非特权容器（例如 Incus）时，libvirt 建不了虚拟机，报 `Unable to set XATTR trusted.libvirt.security.dac`。现在 libvirt 不再把文件原来的属主记进扩展属性，这些文件本来就随 job 一起丢掉。

`ansible-builder` 的 Dockerfile 没有改动，只是一起发新版本号。

### Upgrade Notes

`copier update` 时带上 `-d builder_tag=v1.5.2`，它不会自己改。没有 vagrant 测试的仓库可以不升。

### Changes

#### Bug Fixes

- **images**: Libvirt works when the runner's host is an unprivileged container (#96) (55b1f458)

## v1.5.1

### Summary

- **Python 3.14.6 → 3.14.11**。3.9.25 已经是 3.9 的最后一版，不变。
- **新增 Python 3.15.3**，为 ansible-core 2.22 准备：它的目标范围是 3.9–3.15。ansible-core 2.21 不认识 3.15，会忽略它，行为不变。

### Upgrade Notes

`copier update` 时带上 `-d builder_tag=v1.5.1`，它不会自己改。仓库的默认 Python（`.python-version`）仍是 3.14。

### Changes

#### Build and CI

- **images**: Python 3.14.11, plus 3.15.3 for ansible-core 2.22 (#76) (df6938f9)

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
