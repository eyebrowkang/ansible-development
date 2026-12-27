# Ansible development

个人的 Ansible 开发工具箱（meta-repo）：用 **copier 模板**生成自包含的 Ansible **role 或 collection**（`kind` 开关），用 **uv** 管理工具链，用 **molecule** 双轨测试（Docker + Vagrant/libvirt），并为 **GitHub Actions** 与自托管 **Forgejo Actions** 提供开箱即用的 CI，依赖版本由本仓库的 **Renovate** 统一升级，以及可选的 release 自动化（GitHub release-please / Forgejo Release PR；collection 走 antsibull-changelog）。

> 旧的 conda 版脚手架已归档在 git tag `archive/conda-scaffold-v0`。

## 这个仓库是什么

它本身**不持有依赖**——依赖契约下沉到每个生成的 role（各自的 `pyproject.toml` + `uv.lock`）。本仓库只持有：

| 路径 | 作用 |
|------|------|
| `templates/role/` | copier role 模板（`kind=role`） |
| `templates/collection/` | copier collection 模板（`kind=collection`） |
| `images/builder/` | CI builder 镜像（预烤工具链，推 Forgejo registry） |
| `docs/` | 工作流文档 |
| `roles/` `collections/` | 薄工作区（内容被 gitignore，各自是独立 git 仓库） |

## 主机依赖

- [uv](https://docs.astral.sh/uv/)（取代 conda/miniforge）
- Docker（docker 测试轨）
- `make`
- VM 测试轨，按发行版安装，再运行 `vagrant plugin install vagrant-libvirt`：
  - Debian 13：`qemu-system-x86`、`qemu-utils`、`libvirt-daemon-system`、`libvirt-clients`、`vagrant`；编译 `libvirt-python` 要 `libvirt-dev`、`pkg-config`、`gcc`
  - Arch Linux：`qemu-full`、`vagrant`、`libvirt`、`virt-manager`、`dnsmasq`、`nftables`

## 快速开始

```bash
# 1. 装好脚手架自己的工具（copier 等）
uv sync

# 2. 生成一个新 role（collection 见 docs/creating-a-collection.md）
#    正式 role 用远程 URL（_src_path 可移植，copier update 才干净）：
uv run copier copy https://git.utlas.de/eyebrowkang/ansible-development.git roles/eyebrowkang.myrole
#    （仅脚手架本地调试可用 `uv run copier copy --vcs-ref=HEAD . <dest>`：--vcs-ref=HEAD 用当前提交而非最新 tag；会记下不可移植的 _src_path: .）
# 按提示回答 kind=role / role_name / namespace / CI 平台 / 是否含 vagrant / 是否要 release 自动化 ...

# 3. 进入 role；先 git init（必需！roles/ 被脚手架 gitignore，
#    role 不是独立 git 仓库的话 molecule 找不到 scenario，报 "glob failed"）
cd roles/eyebrowkang.myrole
git init && git add -A && git commit -m "init from template"
uv sync
make test        # docker 场景（快）
make test-vm     # vagrant/libvirt 场景（需 KVM）
make lint
```

## 测试双轨

- **docker（`molecule/default`）**：快、轻；本地、GitHub 公共 runner、Forgejo 都能跑。覆盖 80%——装包、模板、配置、幂等。
- **vagrant（`molecule/vagrant`）**：真实 VM；覆盖内核模块、真实网络、reboot、systemd 深层。本地 + 自托管 Forgejo 的 privileged runner（默认 `[ubuntu-24.04, privileged]`，CI 里默认容器化跑）。

## CI

生成的 role 自带：

- `.github/workflows/ci.yml`——公共 runner 上跑 lint + docker 场景；
- `.forgejo/workflows/{lint,molecule}.yml`——用 builder 镜像跑 lint + docker；vagrant 在 privileged runner（默认 `[ubuntu-24.04, privileged]`）上**容器化**（`ansible-builder-vagrant` + `--privileged`）跑。
- **依赖更新**：生成的仓库不跑 Renovate。工具链、Actions、镜像的版本都由模板决定，Renovate 只在脚手架里升级模板，各仓库通过 `copier update` 拿到（见 [docs/updating-from-template.md](docs/updating-from-template.md)）。
- **发布**（可选）：role 在 GitHub 走 release-please（`release_automation`）、Forgejo 走 Release PR（`forgejo_release`）；collection 走 antsibull-changelog（`collection_release` 发 Galaxy / `collection_forgejo_release` 建 Forgejo release）。

> docker / vagrant 两轨均可选（`include_docker` / `include_vagrant`，至少开一个）；另有只在本地跑的模拟 arm64 场景（`include_arm64`，默认关）。细节见 [docs/ci-overview.md](docs/ci-overview.md)。

## 发布（维护者）

脚手架和 builder 镜像是两条独立的发布线（`.forgejo/release-lines`），都走 Release PR，可以同时发：

| 发布线 | tag | 说明写在 | 包含的改动 |
|---|---|---|---|
| 脚手架（`copier update` 的目标） | `vX.Y.Z` | `CHANGELOG.md` | `images/builder/` 以外的 |
| builder 镜像（`builder_tag` 钉的版本） | `builder/vX.Y.Z` | `images/builder/CHANGELOG.md` | `images/builder/` 里的 |

1. Actions → **release-prepare** → Run workflow，填完整的 tag（`v1.10.0` 或 `builder/v1.5.0`）。
2. 在自动开出的 Release PR 里编辑 CHANGELOG，写 `Summary` 和 `Upgrade Notes`；`Changes` 由 git-cliff 生成，不手改。
3. 合并。tag 自动打上，`release.yml` 建 Forgejo release；`builder/v*` 还会让 `image.yml` 推送镜像 `vX.Y.Z`。

发脚手架版本前，运行 `scripts/bump-arm64-image.sh` 把 arm64 场景的云镜像换成最新构建（Renovate 管不了它：URL 和 SHA512 要一起改），
再在一个开了 `include_arm64` 的 role 里跑 `make test-arm64`。

日常推 main 时，`images/builder/` 变了才构建镜像，推 `latest` 和 `sha-<7 位>`。发 builder 版本前，先用这个 `sha-<7 位>`
作为 `builder_tag` 手动跑一遍 `test-template`。依赖新镜像特性的脚手架版本，要等对应的 `builder/v*` 发布**之后**再发。

流程的细节、出错怎么处理、integration 怎么配，见 ci-playbook 的 [release.md](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/release.md)、
[multi-line.md](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/multi-line.md) 和 [credentials.md](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/credentials.md)。

> **一个 commit 只打一个版本 tag。** 两个版本 tag 打在同一个 commit 上，`git describe` 会选错，copier 会把 `_commit` 记成 builder 的 tag。
> Release PR 每次合并都产生自己的提交，不会撞上；手动打 tag 时要注意。

## 进一步阅读

- [docs/design-principles.md](docs/design-principles.md)——生成的 role 和 collection 共同遵循的设计原则：逻辑清晰、简单，保持边界感
- [docs/creating-a-role.md](docs/creating-a-role.md)——copier copy / update 流程、GitHub release-please 与 Forgejo Release PR、tasks/ 拆分约定
- [docs/creating-a-collection.md](docs/creating-a-collection.md)——生成 collection、sanity + molecule 测试
- [docs/ci-overview.md](docs/ci-overview.md)——GitHub vs Forgejo、DooD、builder 镜像
- [docs/molecule-testing.md](docs/molecule-testing.md)——生成的场景测了什么，怎么扩展（多场景、多发行版、负向测试、最低版本）
- [docs/molecule-plugins.md](docs/molecule-plugins.md)——docker 场景为什么不用 molecule-plugins，vagrant 场景怎么用它

## Thanks

- <https://github.com/ansible-community/molecule-plugins/issues/301>
