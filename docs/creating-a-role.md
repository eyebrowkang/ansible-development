# 创建与维护一个 role

## 生成

推荐用**远程 URL** 生成（也是 `copier update` 拉取的源，记下的 `_src_path` 可移植）：

```bash
uv sync                       # 一次性：装好 copier
copier copy https://git.utlas.de/eyebrowkang/ansible-development.git roles/<namespace>.<name>
```

> 仅做脚手架本地调试时可用 `uv run copier copy --vcs-ref=HEAD . <dest>`（`--vcs-ref=HEAD` 才生成当前提交——copier 对本地 git 仓库默认用最新 tag，否则会静默测到上个已发布版本），但它把 `_src_path` 记成 `.`（不可移植）——
> 进了 role 目录后 `copier update` 会失效。正式 role 别用这种；要用本地源就给**绝对路径**。

copier 会询问（见仓库根的 [`copier.yml`](../copier.yml)）：

| 问题 | 说明 |
|------|------|
| `role_name` | 小写，作为 Galaxy role_name |
| `namespace` | Galaxy 命名空间 / 作者 |
| `min_ansible_version` | 写入 meta/main.yml（默认 `2.21.0`；须 ≥ 2.18.0，且不高于开发工具链的 2.22.x）；低于工具链时 CI 多一个 floor 作业 |
| `galaxy_collections` | 运行时依赖的 collection。默认为空，只用 `ansible.builtin` 就不用填。版本范围限定在一个测过的大版本（如 `>=14,<15`），并确认这个大版本的 `requires_ansible` 不高于 `min_ansible_version` |
| `license` | meta 里记录的 SPDX id |
| `ci_platform` | github / forgejo / both |
| `include_docker` | 是否生成 docker 场景（快；GitHub public runner 与 Forgejo 都能跑；默认开） |
| `include_vagrant` | 是否生成 vagrant+libvirt 场景（VM 专属：内核模块、reboot、真实网络；role 默认开）。**与 `include_docker` 至少开一个**，否则校验报错 |
| `include_arm64` | 是否生成 arm64 场景（默认关）：用 libvirt 模拟一台 Debian 13 arm64 虚拟机，复用 docker 场景（关着时用 vagrant 场景）的 converge、verify 和测试变量。很慢，只在本地用 `make test-arm64` 跑，不进 CI；见 [molecule-testing.md](molecule-testing.md) 的「arm64 场景」 |
| `needs_systemd` | docker 场景是否用 systemd 镜像 |
| `shell_templates` | role 是否渲染 shell 模板（`templates/**/*.sh.j2`）并需 shellcheck（生成 `tests/` + lint 步骤） |
| `release_automation` | （仅 `ci_platform` 含 github 时问）生成 GitHub release 自动化：release-please + 语义化 PR 标题检查 + Galaxy 导入 |
| `forgejo_release` | （仅 `ci_platform` 含 forgejo 时问，纯 forgejo 默认开）用 Release PR 发版：release-prepare 开 PR（Changes 由 git-cliff 生成），人写 Summary / Upgrade Notes 并合并 → 自动打 `vX.Y.Z` tag → 建 Forgejo release。要给仓库建一条 integration，见「Forgejo Release PR」 |
| `forgejo_url` | （仅 `ci_platform` 含 forgejo 时问）Forgejo 实例地址，如 `https://git.example.com`；`builder_registry` 的默认值由它的主机名推出 |
| `forgejo_runner_label` | （同上）Forgejo 容器 job（lint、docker molecule、collection 的 release）的 `runs-on` label，默认 `ubuntu-24.04`；role 的发版 workflow 固定用 `ubuntu-24.04` |
| `forgejo_vagrant_runner_labels` | （`ci_platform` 含 forgejo 且开了 `include_vagrant` 时问）vagrant job 的 `runs-on` label 列表（YAML 列表），默认 `[ubuntu-24.04, privileged]`；那台 runner 要配置成 privileged 并能用 `/dev/kvm` |
| `forgejo_molecule_trigger` | （同上）Forgejo 的 `molecule.yml` 何时运行：`push`（默认，推送 main 时和手动）或 `dispatch`（只手动，运行时勾选要跑的场景，每个场景一个布尔输入）。molecule 跑得久、自托管 runner 没有隔离时选 `dispatch`；已有仓库用 `uvx copier update --trust --defaults -d forgejo_molecule_trigger=dispatch` 切换 |
| `builder_registry` | Forgejo builder 镜像所在 registry |
| `builder_tag` | builder 镜像 tag —— 应填不可变 tag（`builder/v*` 发布的 `vX.Y.Z`，或 main 上的 `sha-ab12cd3`），别用 `latest`：它会变，runner 关着 `force_pull` 时还会过时；默认是占位 `sha-REPLACE_ME`，记得替换 |

> **目录命名约定**：role 目录用 `<namespace>.<name>`（与 converge 里的 `role: namespace.role_name` 对应，molecule 把上级目录加入 `ANSIBLE_ROLES_PATH`）。

## 生成后：先 git init（必需）

```bash
cd roles/<namespace>.<name>
git init && git add -A && git commit -m "init from template"
uv sync
git add uv.lock && git commit -m "uv.lock"   # CI 装的就是它（uv sync --locked）
make test
```

`git init` **不是可选的**：脚手架的 `.gitignore` 把 `roles/*` 整个忽略，molecule/ansible-compat 走 git 收集 role 文件时会因此找不到 scenario，报 `'molecule/<scenario>/molecule.yml' glob failed`。让 role 成为**独立 git 仓库**后即正常——这也正是设计意图（每个 role 自带 git、可独立 CI），并且是 `copier update` 的前提。

## 拉取模板更新

已生成的 role 是 copier 管理的；脚手架发新 `vX.Y.Z` 版后，把模板改进三方合并回填：

```bash
cd roles/<namespace>.<name>
uvx copier update --trust --defaults    # 要求 role 是干净的 git 仓库
```

**完整通用流程**（前提、开分支、查冲突标记、验证、提 PR、会改动什么）见 [用 copier update 拉取模板更新](updating-from-template.md)。

> `kind` 默认 `role`，所以不必显式带 `-d kind=role`。生成 collection 见 [creating-a-collection.md](creating-a-collection.md)。

## release 自动化（仅 GitHub）

`release_automation`（默认开，仅在 `ci_platform` 含 github 时询问）生成一整套 GitHub release 自动化：

- `release-please-config.json` + `.release-please-manifest.json`——[release-please](https://github.com/googleapis/release-please) 按 conventional commits 自动开 release PR、打 tag、写 CHANGELOG。
- `.github/workflows/release.yml`——release-please + 发布后 `ansible-galaxy role import` 导入 Galaxy。
- `.github/workflows/pr-title.yml`——校验 PR 标题为 conventional commit（squash 合并用 PR 标题作 commit message，release-please 要解析它）。

需配置 secrets：`AUTOMATION_TOKEN`（细粒度 PAT，缺省回退 `GITHUB_TOKEN`）、`GALAXY_API_KEY`。

> forgejo-only 的 role 不问 `release_automation`、也不生成这些文件。

## 仓库治理（GitHub，一次性）

新仓库的一次性治理——分支保护、squash 合并策略、Actions token、必需检查——用脚手架的 [`scripts/setup-repo.sh`](../scripts/setup-repo.sh) 统一应用，对每个 role 仓库复用同一套规则。**在首次 CI 跑过之后**运行（GitHub 按名字匹配必需检查的 context，得先存在）：

```bash
# 默认必需检查：lint, molecule-docker, pr-title
scripts/setup-repo.sh <owner>/<repo>

# 检查名要对上仓库实际的 job——带发行版矩阵的 role 这样传：
scripts/setup-repo.sh <owner>/ansible-role-x \
  "lint,molecule-docker (debian12),molecule-docker (ubuntu2404),pr-title"
```

它设置：squash-only 合并（PR 标题作 commit message）+ 合并后自动删分支、Actions token 默认只读（`release.yml` 自己用 `permissions` 要写权限）、可建 PR（release-please 需要）、`main-protection` ruleset（必需 PR + 必需检查、禁 force-push/删分支、repo admin 留紧急 bypass）。随后按需配 secrets：`GALAXY_API_KEY`、`AUTOMATION_TOKEN`。

> 仅 GitHub（`gh` + GitHub rulesets API）。`include_docker=false` 的 vagrant-only role 在 GitHub 上没有 molecule job，必需检查传 `"lint,pr-title"`。Forgejo 的分支保护是另一套 API，本脚本未覆盖。

## 依赖更新

模板不生成 `renovate.json`。工具链的版本范围（`pyproject.toml`）、Actions、molecule 的镜像和它自己用的 collection 都由模板决定，升级只有一条路径：

1. 脚手架自己接入 Renovate（根目录的 `renovate.json`），升级 PR 改的是模板，经过脚手架自测后发版。
2. 各仓库 `copier update` 到新版本，同时 `uv lock --upgrade` 刷新 `uv.lock`（见 [updating-from-template.md](updating-from-template.md)）。

在生成的仓库里直接改这些版本，下次 `copier update` 可能冲突；要升级就改模板。仓库自己特有的依赖（比如测试用到的软件版本）不在此列，由仓库自己接入 Renovate（见 [updating-from-template.md](updating-from-template.md) 的「依赖版本」）。

molecule 自己用的 collection（`community.docker` 和它依赖的 `community.library_inventory_filtering`，vagrant 场景的 `community.vagrant`）从 GitHub 的 git tag 安装，固定到测试过的版本：Galaxy 停机时测试照常能跑。role 或 collection 的运行依赖（`galaxy_collections`、`collection_dependencies`）仍写 Galaxy 的版本范围，和使用者安装时一样；不想让 CI 依赖 Galaxy 的仓库，在自己的 `collections.yml` 里把它们也换成 git tag，连同它们的依赖一起列出。

运行依赖的版本范围是仓库自己的选择，记录在 `.copier-answers.yml` 里，模板升级不会改它；要换大版本，带上完整的新答案跑一次 `copier update`（role 用 `-d 'galaxy_collections=[…]'`，collection 用 `-d 'collection_dependencies={…}'`）。范围写成 `>=14,<15`，上界限定在已测的大版本。仓库自己用 Renovate 跟踪它时，Renovate 能把它整体换成新的大版本（`>=15,<16`），`>=14.0.0,<15.0.0` 却会被它改成小版本范围；ansible-galaxy 对两种写法的匹配结果相同。

## Forgejo Release PR（自托管）

`forgejo_release`（仅 `ci_platform` 含 forgejo 时询问；纯 forgejo 默认开，`both` 默认关以免与 release-please 重复）生成 ci-playbook 的发版流程，不发 Galaxy：

- `.forgejo/workflows/release-prepare.yml`——手动运行、填版本号，开 Release PR；PR 合并后校验并打 tag。
- `.forgejo/workflows/release.yml`——`v*` tag → Forgejo release，正文是 `CHANGELOG.md` 里这个版本的章节。
- `.forgejo/workflows/pr-checks.yml`——PR 标题符合 Conventional Commits；Release PR 的说明写完了、Changes 和 main 一致。
- `.forgejo/release.sh`、`cliff.toml`——上面几个 workflow 共用的脚本和 git-cliff 配置。
- `CHANGELOG.md`——空的种子，第一次 release-prepare 往里加章节。

每个仓库先做一次（[credentials.md](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/credentials.md) 的 C）：

1. 在 Forgejo 上建一条 integration，claim 只认本仓库、`refs/heads/main` 和 `release-prepare.yml`，资源只选本仓库，权限 `repository: write`。
2. 把它的 audience 设成仓库变量 `RELEASE_OIDC_AUDIENCE`。
3. 仓库设置 → 标签保护，加 `v*`。

发版：

1. Actions → release-prepare → Run workflow，填 `v0.2.0`。
2. 在自动开出的 PR 里编辑 `CHANGELOG.md`，把 `Summary` 和 `Upgrade Notes` 的 TODO 换掉（没有升级步骤就写 `None.`）。`Changes` 不手改。
3. 合并。tag 和 release 自动完成。

出错怎么处理、为什么这样设计，见 [release.md](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/release.md)。`both` 平台若两个开关都开会同时有两套发布，通常只用其一。

这几个文件是静态的，`runs-on` 固定 `ubuntu-24.04`，不跟 `forgejo_runner_label` 走；还引用了 `git.utlas.de/actions` 上的共享 action，runner 要能访问到。

## tasks/ 拆分约定（推荐，非强制）

role 复杂后，建议把 `tasks/main.yml` 按阶段拆分、用 `include_tasks` + `when` 串起来：

```yaml
# tasks/main.yml
- name: Validate
  ansible.builtin.include_tasks: validate.yml
- name: Install
  ansible.builtin.include_tasks: install.yml
  when: not (myrole_upgrade | bool)
- name: Configure
  ansible.builtin.include_tasks: configure.yml
- name: Service
  ansible.builtin.include_tasks: service.yml
```

约定（非强制——模板只给一个占位 `main.yml`，怎么拆由你定）：

- 阶段文件职责单一：`validate` / `install` / `configure` / `service` / `upgrade` …
- 对外变量用 `<role_name>_` 前缀（ansible-lint `var-naming` 的 production 要求）；内部计算的中间变量用 `_<role_name>_` 前缀。任务里用 `vars`、`register`、`set_fact` 设置的变量也一样，由脚手架自己的规则 `role-var-prefix`（`.config/ansible-lint-rules/`）检查：任务级 `vars` 会被 playbook 里同名的 `register` 或 `set_fact` 盖掉，短名字撞上了不会报错，role 的行为却变了。确实要例外时，在任务上写 `# noqa: role-var-prefix`。
