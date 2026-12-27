# 创建与维护一个 collection

脚手架的 `kind` 开关决定生成 role 还是 collection（见仓库根 [`copier.yml`](../copier.yml)）。
collection 走 `kind=collection`，生成进 `collections/ansible_collections/<namespace>/<name>`。

## 生成

```bash
uv sync                       # 一次性：装好 copier
# 正式 collection 用远程 URL（_src_path 可移植，copier update 才干净）：
copier copy https://git.utlas.de/eyebrowkang/ansible-development.git \
  collections/ansible_collections/<namespace>/<name> -d kind=collection
# 仅脚手架本地调试用（_src_path: . 不可移植；--vcs-ref=HEAD 才生成当前提交，否则 copier 默认用最新 tag）：
uv run copier copy --vcs-ref=HEAD . collections/ansible_collections/<namespace>/<name> -d kind=collection
```

copier 会询问（collection 相关）：

| 问题 | 说明 |
|------|------|
| `collection_name` | 小写，galaxy.yml 的 `name` |
| `collection_description` | 一行描述 |
| `collection_dependencies` | galaxy.yml 的 `dependencies`（`name: version` 映射）。默认为空，只用 `ansible.builtin` 就不用填。版本范围限定在一个测过的大版本（如 `>=14,<15`），并确认这个大版本的 `requires_ansible` 不高于 `min_ansible_version` |
| `collection_tags` | galaxy.yml tags——**必须含一个 Galaxy 命名 tag**（`tools`/`infrastructure`/`linux`…），否则 ansible-lint 的 `galaxy[tags]` 报错 |
| `include_plugins` | 是否脚手架示例插件（一个 filter + 一个 module，共享 `module_utils`）+ 单测，并打开 `ansible-test units`（默认关；关时 collection 保持 roles-only）。开启时隐含 `include_unit_tests` |
| `include_unit_tests` | （仅 `include_plugins` 关时问；默认关）只接 `ansible-test units`，不要示例插件：`units` Make target、CI 的 `units` job、空的 `tests/unit/`（`.gitkeep`）。给有自己插件的 collection |
| `collection_release` | （仅 `ci_platform` 含 github 时问）GitHub→Galaxy 发布：本地 bump+changelog+commit 后 push `vX.Y.Z` tag（如 `v0.2.0`；`galaxy.yml` 里仍是 `0.2.0`）→ workflow 校验并构建该不可变 tag、`ansible-galaxy collection publish` 到 Galaxy + 建 GitHub release。需 `GALAXY_API_KEY` secret |
| `collection_forgejo_release` | （仅 `ci_platform` 含 forgejo 时问；纯 forgejo 默认开，`both` 默认关）Forgejo tag 驱动发布：本地 bump+changelog+commit 后 push `vX.Y.Z` tag → workflow 校验并构建该不可变 tag + 建 Forgejo release 附 tarball 和 `SHA256SUMS`（不发 Galaxy） |

外加共享问题：`namespace`、`author`、`license`、`min_ansible_version`、`ci_platform`、`include_docker`、`include_vagrant`、`include_arm64`、（forgejo 时）`forgejo_url`、`forgejo_runner_label`、`forgejo_vagrant_runner_labels`、`forgejo_molecule_trigger`、`builder_*`，含义见 [creating-a-role.md](creating-a-role.md)。

- `galaxy.yml` 的 `repository`/`homepage`/`issues`：纯 forgejo 时指向 `<forgejo_url>/<namespace>/ansible-collection-<name>`，含 github 时指向 GitHub。
- 示例 role 的变量用 `<collection>_<role>_` 前缀（如 `testcoll_example_marker_path`）：Ansible 变量是一个扁平的命名空间，裸的 `<role>_` 前缀（`example_`、`install_`）在 inventory 里看不出属于谁，也会和别的 collection 的同名 role 冲突。ansible-lint 的 `var-naming[no-role-prefix]` 要求裸 role 名前缀，所以 collection 的 `.ansible-lint` 跳过这条规则（role 的不跳过）。代替它的是脚手架自己的规则 `role-var-prefix`（`.config/ansible-lint-rules/`）：`tasks/`、`handlers/` 里用 `vars`、`register`、`set_fact` 设置的变量不带这个前缀，`make lint` 就报错。`defaults/` 和 `vars/` 里的变量它不查，靠自觉。collection 内的 role 名本身用短名（`install`、`config`），FQCN 已经带了 collection 名。
- `min_ansible_version` 高于 2.19 时，collection 的 `.ansible-lint` 自动带 `supported_ansible_also`：ansible-lint 的 meta-runtime 规则只认到 2.19，而且只检查 `meta/runtime.yml` 的 `requires_ansible`，所以 role 不需要。

> **molecule 场景开关（`include_docker` / `include_vagrant`）**：与 role 共享。`include_docker`（默认开）生成 `extensions/molecule/default/`（docker，example role）；`include_vagrant`（默认开）生成 `extensions/molecule/vagrant/`（vagrant+libvirt，靠短名解析 example role）。两者至少开一个，否则 copier 校验报错。

> **目录命名约定（强制）**：collection 必须放在 `…/ansible_collections/<namespace>/<collection_name>/`。
> `ansible-test sanity` 从路径（不是 galaxy.yml）推断 namespace/name；放错路径会直接报 "must be run from within a collection"。脚手架的 `collections/` 工作区天然满足这个布局。

## 生成后：先 git init（必需）

```bash
cd collections/ansible_collections/<namespace>/<name>
git init && git add -A && git commit -m "init from template"
uv sync
git add uv.lock && git commit -m "uv.lock"   # CI 装的就是它（uv sync --locked）
make lint        # yamllint + ansible-lint
make sanity      # ansible-test sanity（--venv，不需 docker）
make test        # molecule（example role）
```

`git init` 的原因同 role：脚手架 gitignore 了 `collections/*`，molecule 走 git 收集文件，不是独立 git 仓库会报 `glob failed`。

## 生成了什么

| 路径 | 作用 |
|------|------|
| `galaxy.yml` | collection 元数据（含 `repository`/`tags`——Galaxy/ansible-lint 要求，记得改成你的真实 URL） |
| `meta/runtime.yml` | `requires_ansible`（用完整 `X.Y.Z`） |
| `roles/example/` | 一个占位 role；按需复制成更多 role |
| `extensions/molecule/default/` | docker molecule 场景（`include_docker` 时；collection 的场景放这里，不是顶层 `molecule/`） |
| `extensions/molecule/vagrant/` | vagrant+libvirt 场景（`include_vagrant` 时；与 standalone role 的 vagrant 场景对齐，靠短名解析 example role） |
| `extensions/molecule/arm64/` | 模拟的 arm64 虚拟机场景（`include_arm64` 时，默认关；只在本地用 `make test-arm64` 跑） |
| `.config/molecule/config.yml` | 所有场景共用的 molecule 配置：关掉 prerun，设置 `ANSIBLE_COLLECTIONS_PATH` 和 `ANSIBLE_ROLES_PATH`（见下文「两类测试」）。不进 Galaxy artifact（`build_ignore`） |
| `CHANGELOG.md` | ansible-lint `galaxy[no-changelog]` 要求 |
| `pyproject.toml` + `Makefile` | uv 工具链 + 本地 target |
| `plugins/`（`include_plugins` 时） | 示例 filter（`filter/to_upper.py`）+ module（`modules/example_fact.py`）+ 共享 `module_utils/greeting.py`。module 带 GPLv3 头（ansible 约定，`validate-modules` 强制，与 collection 自身 license 无关），author 写成 `name (@handle)` 以过 doc 校验 |
| `tests/unit/`（`include_unit_tests` 时） | `ansible-test units` 跑的单测：`include_plugins` 时是 filter 与 module_utils 的示例单测，否则只有一个 `.gitkeep`（目录不存在时 `ansible-test units` 直接报错，空目录则跳过）。`tests/` 不进 Galaxy artifact（`build_ignore`），测试从发版 tag 的 clone 里跑 |

## 两类测试

- **`make sanity`** = `ansible-test sanity --venv`。用 `--venv`（不是 `--docker`）：sanity 各测试在独立 venv 里跑，**不需 docker**，因此在 Forgejo DooD runner 上也不会踩 "兄弟容器 bind-mount 挂到宿主路径" 的坑。慢但全面，是 Galaxy 的标准门禁。
- **`make test`** = molecule 跑 `roles/example`（docker 场景，`include_docker` 时）。场景在 collection 根的 `extensions/molecule/`，`converge.yml` 用**短名** `roles: [example]`，靠 `ANSIBLE_ROLES_PATH=${MOLECULE_PROJECT_DIRECTORY}/roles` 解析——这样 molecule 的 create/destroy playbook 不会被 ansible-lint 当成 role 内容（否则 `var-naming[no-role-prefix]` 误报）。
  - 这个变量和下面两项都写在 collection 根的 `.config/molecule/config.yml` 里。molecule 会把每个场景的 `molecule.yml` 合并到它上面，所以对所有场景生效，包括以后新加的场景。
  - **`prerun: false`**：molecule 的 prerun 会在每条命令（连 `molecule syntax` 也算）前把被测 collection 装进 `~/.ansible/collections`。工作区一改，这份副本就过时了；ansible-lint 会警告 "Another version ... was found"，并且按 FQCN 解析到的是这份旧副本。关掉 prerun 后，`galaxy.yml` 的 `dependencies` 不再被自动安装，所以要同时写进各场景的 `collections.yml`，由 `dependency: galaxy` 这一步安装（模板生成的已经这样写了）。
  - **`ANSIBLE_COLLECTIONS_PATH`**：第一项是 `${MOLECULE_PROJECT_DIRECTORY}/../../..`，也就是 collection 所在的 `ansible_collections/<ns>/<name>` 的上一层（ansible-test 本来就要求这个布局），所以 FQCN（本 collection 的 role、模块、插件）直接解析到工作区；后面接 Ansible 默认的两个路径，`collections.yml` 装的依赖在那里。
  - 从旧模板升级上来的 collection，`~/.ansible/collections/ansible_collections/<ns>/<name>` 里可能还留着旧副本，删掉一次即可。
- **`make test-vm`** = molecule 跑 vagrant 场景（`include_vagrant` 时；需 `uv sync --group vagrant` + libvirt/KVM）。见 [molecule-plugins.md](molecule-plugins.md)。
- **`make test-arm64`** = molecule 跑 arm64 场景（`include_arm64` 时）：一台模拟的 Debian 13 arm64 虚拟机，不进 CI，见 [molecule-testing.md](molecule-testing.md) 的「arm64 场景」。
- **`make units`** = `ansible-test units --venv`（`include_unit_tests` 时生成，`include_plugins` 隐含它）。跑 `tests/unit/` 下的单测，无需 docker。新加的测试文件要先 `git add`：`ansible-test` 经 git 收集目标，未跟踪的测试会被静默跳过。CI 里 forgejo `lint.yml` / github `ci.yml` 都有对应 `units` job，脚手架自测的 `smoke-collection-plugins` 还会连 sanity 一起跑。

## CI

- `.github/workflows/ci.yml`——public runner 上 lint + sanity + molecule（用 `path: ansible_collections/<ns>/<name>` checkout 满足 ansible-test 的布局要求）。
- `.forgejo/workflows/{lint,molecule}.yml`——builder 镜像跑 lint + sanity；`molecule.yml` 经 DooD 跑 example role，声明的最低 ansible-core 低于工具链时再用那个版本跑一遍（`docker-floor`）。

## 拉取模板更新

```bash
cd collections/ansible_collections/<namespace>/<name>
uvx copier update --trust --defaults
```

完整通用流程见 [用 copier update 拉取模板更新](updating-from-template.md)。

## 插件（plugins）

`include_plugins`（默认关）脚手架一组可直接替换的示例插件 + 单测，并把 `ansible-test units` 接进 CI：

- `plugins/filter/to_upper.py`——示例 filter；`plugins/modules/example_fact.py`——示例 module；二者的逻辑都收在 `plugins/module_utils/greeting.py`（共享 helper，便于单测）。
- `tests/unit/plugins/`——`filter` 与 `module_utils` 的单测，导入用全限定路径 `ansible_collections.<ns>.<name>.plugins.…`，`ansible-test units --venv` 跑（`make units`）。
- module 的两个 ansible 约定坑：**GPLv3 头**（`validate-modules` 强制，所有 ansible module 都要，跟 collection 自身 license 无关），**author 写成 `name (@handle)`**（否则 `ansible-doc`/`validate-modules` 报 author 格式错）——模板都已处理，示例插件能直接过 `make sanity` + `make units`，无需任何 `tests/sanity/ignore-*.txt`。
- `tests/` 始终不进 Galaxy artifact（`galaxy.yml` 的 `build_ignore`）：测试从发版 tag 的 clone 里跑。单测可能读 artifact 里没有的文件（比如 `galaxy.yml`），装好的 collection 里本来就跑不通。

### 只要单测接线（`include_unit_tests`）

collection 有自己的插件、不想要示例时，`include_plugins` 保持关，打开 `include_unit_tests`：只生成接线（`units` target、CI job、`tests/unit/.gitkeep`），不生成示例插件和示例单测。已有的 collection 用一次 update 打开它：

```bash
uvx copier update --trust --defaults -d include_unit_tests=true
```

之后 `.copier-answers.yml` 记下 `include_unit_tests: true`，后续 update 会一直维护这些接线，不必在本地手工保留。脚手架自测的 `update-collection` 有一个 `enable-unit-tests` 变体专门覆盖这条路径。

开着 `include_plugins` 的 collection 以后要关掉它、但保留单测接线时，update 要同时带 `-d include_plugins=false -d include_unit_tests=true`：开着插件时 `include_unit_tests` 不被询问、也不记进答案文件，关掉后它第一次被询问，默认值随 `include_plugins` 已是 false，单用 `--defaults` 会把接线删掉。

## 维护脚本（`scripts/`）

collection 自带的维护脚本（生成 checksum 表、检查文档等）放在 `scripts/`，**不写 shebang、不加可执行权限**，由 Makefile 用 `uv run python scripts/<name>.py` 调用。

原因是 `ansible-test sanity` 的 `shebang` 测试：collection 里带 shebang 的非模块文件只能写 `#!/usr/bin/env python`，写 `#!/usr/bin/env python3` 会报 `unexpected non-module shebang`；而 Debian 默认没有 `python` 命令，写成 `python` 又没法直接执行。不写 shebang 就两边都不碰。

模板生成的 `galaxy.yml` 已经在 `build_ignore` 里列了 `scripts`，这些脚本不进 Galaxy artifact。

## 发布自动化（antsibull-changelog）

两个开关——`collection_release`（GitHub→Galaxy）与 `collection_forgejo_release`（Forgejo），changelog 都用 **antsibull-changelog**（fragment 驱动，不是 commit 驱动）：

- `changelogs/config.yaml` + `changelogs/fragments/`——每次改动加一个 fragment（`changelogs/fragments/<名字>.yml`，顶层键是 section：`minor_changes` / `bugfixes` / `breaking_changes` / …）。
- 发布——**先准备、后打 tag**。tag 用 `vX.Y.Z`（和其他仓库一样），`galaxy.yml` 里是 `X.Y.Z`（Galaxy 只接受这种）。`ansible-galaxy` 安装 `type: git` 源时把 `version:` 当 git ref 用，所以消费端写 `version: "v0.3.0"`；从 Galaxy 装的照旧写 `0.3.0`：
  1. 本地把新版本写进 `galaxy.yml` → `make changelog`（折叠 fragments）→ commit（如 `chore(release): prepare 0.3.0`）；
  2. 在该提交上 `git tag v0.3.0 && git push origin v0.3.0`；
  3. workflow 检出**这个 tag 本身**并校验（`v` + SemVer、去掉 `v` 后与 `galaxy.yml` 版本一致、HEAD 恰为该 tag），`ansible-galaxy collection build` 后发布——**tag 不可变**：不回写分支、不移动 tag：
     - **GitHub**（`.github/workflows/release.yml`）：`ansible-galaxy collection publish` 发到 Galaxy + 建 GitHub release（需 `GALAXY_API_KEY` secret）。
     - **Forgejo**（`.forgejo/workflows/release.yml`，builder 镜像内）：用 `forgejo-release` 建 release 并附 tarball 和 `SHA256SUMS`（附件传完之前是草稿，失败后直接重跑即可），release body 取该版本 changelog 的 `release_summary`（不发 Galaxy，自托管线；用自动注入的 `GITHUB_TOKEN`，无需额外 secret）。
- v1.9.0 及以前的模板用裸 tag（`0.3.0`）。升级后从下一个版本起用 `v`，旧 tag 保留，依赖方升级到新版本时才改 `version:`。README 里从 git 安装的示例（`…collection-x.git,v0.3.0`、`version: v0.3.0`）和检查它的单测，在发第一个 `v` 版本时一起改。
- 依赖方的 `requirements.yml` 要把仓库 URL 写在 `name` 里（`name: https://….git`、`type: git`、`version: v0.3.0`）。写成 `name: eyebrowkang.x` 加 `source:` 时，本机装过这个 collection 后，`ansible-galaxy` 会拿 `v0.3.0` 当语义化版本解析而崩溃（`Non integer values in LooseVersion`，[ansible/ansible#81687](https://github.com/ansible/ansible/issues/81687)）。
- `make changelog` = `antsibull-changelog release`（本地折叠 fragments）。`changelogs/config.yaml` 存在时，`make sanity` 会跑 `ansible-test` 的 `changelog` 测试校验 fragments 与 `changelog.yaml`。
- `both` 平台默认只开 GitHub 那条（`collection_forgejo_release` 默认关）以免双发布——与 role 的 `release_automation`/`forgejo_release` 一致。

## 后续

- collection 与 role 的脚手架现已基本对齐（molecule 双场景、release 自动化、plugins）。
