# Changelog

All notable changes to this project are documented in this file.

## v1.13.0

### Summary

**`make lint` 会检查 role 的任务里设置的变量有没有带 role 前缀**。任务级 `vars` 会被 playbook 里同名的 `register` 或 `set_fact` 盖掉：role 里用了 `started`、`lines` 这样的短名字，撞上了不会报错，role 的行为却变了。`ansible-lint` 自带的 `var-naming` 查不到这种情况，所以模板带上了自己的规则 `role-var-prefix`（`.config/ansible-lint-rules/`）：

- 检查 `tasks/`、`handlers/` 里用 `vars`、`register`、`set_fact` 设置的变量。
- collection 要求 `<collection>_<role>_` 前缀，独立 role 要求 `<role>_`，前面可以加下划线。
- `defaults/` 和 `vars/` 里的变量不查。

### Upgrade Notes

已生成的仓库执行 `uvx copier update --trust --defaults`，再 `uv lock --upgrade`，把 `uv.lock` 一起提交。从 v1.11.0 或更早的版本升级，先看 v1.11.1 的说明。

- **升级后先跑 `make lint`**：报 `role-var-prefix` 的变量，在同一个 PR 里改名。改之前确认带前缀的新名字没有被 role 的其他变量占用。确实要例外的任务写 `# noqa: role-var-prefix`。
- **collection 用 `<role>_` 做前缀的**：不要跳过 `var-naming[no-role-prefix]`，新规则就按 `<role>_` 检查。
- **自己的 `.ansible-lint` 里已经有 `rulesdir` 或 `enable_list` 的**：和模板新加的合并成一份，YAML 里不能有重复的键。

### Changes

#### Features

- **templates**: Lint checks that the variables a role's tasks set carry its prefix (#91) (ce8fcd31)

#### Build and CI

- The self-test doesn't need Galaxy (#90) (f8103b68)

## v1.12.0

### Summary

**同一个 docker 场景可以拆成几个 job 并行跑**：给每个 job 设不同的环境变量 `TEST_INSTANCE_SUFFIX`（如 `-part1`），`create.yml` 把它加到容器名后面，几个 job 就不会互相删容器。inventory 里仍是 platform 的名字；不设这个变量，行为和以前一样。用法见 [docs/ci-overview.md](docs/ci-overview.md)，里面也写了并行的 systemd 容器会用完宿主机 inotify 实例的问题。

### Upgrade Notes

已生成的仓库执行 `uvx copier update --trust --defaults`，再 `uv lock --upgrade`，把 `uv.lock` 一起提交。从 v1.11.0 或更早的版本升级，先看 v1.11.1 的说明。

- **改过 `create.yml`、`destroy.yml` 的仓库可能冲突**：保留自己的改动，再确认容器名和 `address` 都带上了后缀，`destroy.yml` 按 `address` 删容器。
- **其他场景复制了一份 `create.yml`、`destroy.yml`、`collections.yml` 的仓库**：模板只更新 `default` 和 `vagrant` 场景。建议改成引用：`molecule.yml` 里写 `create: ../default/create.yml`，`collections.yml` 用符号链接。

### Changes

#### Features

- **templates**: Parallel jobs of one scenario keep their containers apart (#87) (b2b9f8af)

## v1.11.1

### Summary

一批修复：

- **Galaxy 停机时测试照常能跑**：molecule 自己用的 collection（`community.docker` 和它的依赖、`community.vagrant`）改从 GitHub 的 git tag 安装，固定到测试过的版本。`make test-vm` 会先装好 vagrant 场景的 `collections.yml`，molecule 就不再去 Galaxy 找驱动要的 collection。
- **新仓库默认不带运行依赖**：`galaxy_collections`、`collection_dependencies` 原来默认是 `community.general`，示例 role 用不到。需要的仓库自己填。
- **Forgejo role 发版时，令牌不再出现在命令行参数里**（`release-prepare.yml`）：以前同一台 runner 上的其他进程能看到换取 JWT 用的请求令牌和 JWT 本身。

### Upgrade Notes

已生成的仓库执行 `uvx copier update --trust --defaults`，再 `uv lock --upgrade`，把 `uv.lock` 一起提交。builder 镜像不变。用 `forgejo_release` 的 role 建议尽快升级。

- **运行依赖不会变**：已有仓库的答案记录在 `.copier-answers.yml` 里，update 会沿用。
- **自己改过 molecule 的 `collections.yml` 的仓库会冲突**（比如已经手动换成 git tag），只会出现这一次：模板列出的 collection 取模板一侧；自己加的条目保留，包括写成 git tag 的运行依赖。
- **自己的 `renovate.json` 里跟踪这几个 collection 的规则要删掉**（`community.docker`、`community.library_inventory_filtering`、`community.vagrant`）：以后由模板升级，两边都改就会冲突。自己加的条目可以继续跟踪。
- **`Makefile` 的 `test-vm` 前面加过自己的 target**：可能冲突，自己的 target 保留；`test-vm` 要有先安装 `collections.yml` 的那一行。
- 依赖方的 `requirements.yml` 要把仓库 URL 写在 `name` 里。写成 `name: 命名空间.名字` 加 `source:` 时，换成带 `v` 的 tag 后 `ansible-galaxy` 会崩溃，见 [docs/creating-a-collection.md](docs/creating-a-collection.md)。

### Changes

#### Bug Fixes

- **templates**: Keep the tests running when Galaxy is down (#84) (7d2f36e4)
- **templates**: Oidc-token v1.0.1 keeps the request token out of curl's arguments (#83) (acc42d8e)

#### Documentation

- **collection**: Consumers put the git URL in name, or a v tag crashes ansible-galaxy (#85) (5d6d6d50)

#### Build and CI

- Keep the JWT out of arguments, never overwrite a published builder image (#82) (51666ec3)

## v1.11.0

### Summary

工具链升到 ansible-core 2.22，collection 也开始测声明的最低版本：

- **ansible-core 2.21 → 2.22**：`requires-python` 相应改成 `>=3.13`。默认 Python 仍是 3.14：3.15 上 PyYAML 还没有带 libyaml 的包，`ansible-test sanity` 会跳过 yamllint。
- **`min_ansible_version` 的允许范围改成 2.18–2.22**，默认值仍是 2.21.0。2.17 不支持 Python 3.13，新版 molecule 也不再支持它。
- **collection 有 floor job 了**：声明的最低版本（`meta/runtime.yml`）低于工具链时，CI 用那个版本再跑一遍 `default` 场景，推 main 和手动触发时跑。以前只有 role 有。声明的就是 2.22 时不生成，role 也一样。

### Upgrade Notes

需要 builder `v1.5.1`。已生成的仓库执行 `uvx copier update --trust --defaults -d builder_tag=v1.5.1`（只用 GitHub CI 的仓库不带 `-d`），再 `uv lock --upgrade`，把 `uv.lock` 一起提交。从 v1.10.0 或更早的版本升级，先看 v1.10.1 的说明。

- **声明的最低版本是 2.17 的仓库**：先把 `min_ansible_version`（和 `meta/` 里的声明）提到 2.18.0 以上，否则 `copier update` 会拒绝。
- **`tests/sanity/ignore-2.21.txt`**：`ansible-test` 只读和自己版本对应的文件，有这个文件的 collection 要改名成 `ignore-2.22.txt`，不然原来忽略的检查会重新报错。
- **改过 `molecule` workflow 的 docker job 名字**：新的 `docker-floor` 写的是 `needs: docker`，改成你自己的 job 名。
- **声明 2.21 的仓库也会多一个 floor job**，因为工具链变成了 2.22。不想多跑就把声明提到 2.22.0，使用者也要跟着升级。
- **`pyproject.toml` 里改过 `description`**：可能和 `requires-python` 那一行冲突，保留自己的描述，`requires-python` 取 `>=3.13`。

### Changes

#### Features

- **templates**: Ansible-core 2.22, and a floor job for collections (#80) (5fdcabcc) — **BREAKING**

## v1.10.1

### Summary

一批小修，不改变生成内容的结构：

- **GitHub 模板跟上 Forgejo 模板**：每个 job 都有超时（molecule 45 分钟，其余 15 分钟），`ci.yml` 的 token 只读，checkout 不再把 token 留在 `.git/config`。Forgejo 模板的 checkout 也一样。
- **PR 的检查只跑一次**：以前 PR 分支每推一次，push 和 pull_request 各跑一遍。现在只在推 main、PR 和手动触发时跑，没开 PR 的分支不再自动跑。
- **collection 的 Forgejo 发版失败后可以直接重跑**：改用 `forgejo-release`，附件传完之前 release 是草稿，不会留下缺附件的公开 release。
- **纯 Forgejo collection 的 README 写从 Git 安装**，不再写 Galaxy 上没有的包。
- **`AGENTS.md`、`CLAUDE.md`、`renovate.json` 不进 collection 的构建产物**。
- arm64 场景的 Debian 云镜像换成 20261217-2695。

`scripts/setup-repo.sh` 现在把 GitHub 仓库的默认 token 设成只读，要写权限的 workflow 自己声明。

### Upgrade Notes

已生成的仓库执行 `uvx copier update --trust --defaults -d builder_tag=v1.5.1`（只用 GitHub CI 的仓库不带 `-d`），再 `uv lock --upgrade`，把 `uv.lock` 一起提交。可能遇到的冲突，每处只会出现一次：

- **README 的安装示例**：保留自己写的那几行。
- **`galaxy.yml` 的 `build_ignore`**：不会冲突，但以前手动加过的 `AGENTS.md`、`CLAUDE.md`、`renovate.json` 会重复，删掉一份。
- **改过 workflow 的 checkout 或 arm64 场景 `platforms` 的仓库**：两边都要留，自己的设置保留，再加上 `persist-credentials: false` 或换成新的镜像地址和 SHA512。
- **改过 `ci.yml` 触发条件的仓库**：保留自己的。

### Changes

#### Bug Fixes

- **templates**: Checkouts leave no token in .git/config (#75) (f1e1af38)
- **templates**: GitHub workflows, collection release, README and Renovate fixes (#77) (9c50051c)

#### Build and CI

- **images**: Python 3.14.11, plus 3.15.3 for ansible-core 2.22 (#76) (df6938f9)

## v1.10.0

### Summary

和 [ci-playbook](https://git.utlas.de/eyebrowkang/ci-playbook) 的做法统一，主要影响发版和 CI：

- **collection 的 tag 改成 `vX.Y.Z`**，和其他仓库一样；`galaxy.yml` 里还是 `X.Y.Z`（Galaxy 只接受这种）。release 除了 tarball 还附 `SHA256SUMS`，`v1.0.0-rc.1` 这类 tag 标成预发布。
- **Forgejo role 改用 Release PR 发版**：手动运行 `release-prepare`，在自动开出的 PR 里写说明，合并后自动打 tag、建 release。原来的 `.release-notes/` 和回写 `CHANGELOG.md` 的步骤去掉了。
- **collection 的测试镜像只写一处**：根目录的 `.env.yml` 里有 `TEST_IMAGE`，每个 docker 场景写 `image: ${TEST_IMAGE}`。以前 `copier update` 只会升级示例场景里的第一个 digest，其余的一直停在旧版本。
- **每个 job 都有超时**：lint、sanity、units、release 15 分钟，molecule 45 分钟。以前没写，卡住的 job 要等到 runner 默认的 3 小时才停。
- **发版失败时发邮件**给推 tag 的人（`enable-email-notifications`，要求实例开了 `ENABLE_NOTIFY_MAIL`）。
- **docker 场景不再影响宿主机的 QEMU 模拟**：特权容器里的 `systemd-binfmt` 启动时会清掉整台主机的 binfmt 注册，同一台 runner 上别的仓库正在构建的 arm64 镜像会报 `Failed to exec method`。现在在 `create.yml` 里屏蔽了它。

脚手架自己也改用 Release PR 发版，builder 镜像是单独的一条发布线（`builder/vX.Y.Z`，说明在 `images/builder/CHANGELOG.md`）。

### Upgrade Notes

已生成的仓库执行 `uvx copier update --trust --defaults -d builder_tag=v1.5.0`，再 `uv lock --upgrade`，把 `uv.lock` 一起提交。

**collection**

- 自己加的 docker 场景也改成 `image: ${TEST_IMAGE}`，不要再留一份 digest。改过 `extensions/molecule/default/molecule.yml` 的 `platforms` 的话，这里会冲突一次：保留自己的 platform，只把 `image` 换掉。
- 下一个版本起 tag 带 `v`（`git tag v0.13.0`），release workflow 只认 `v` 开头的 tag。旧 tag 保留，不用重打。README 里从 git 安装的示例和检查它的单测，在发下一个版本时一起改。
- 依赖方升级到带 `v` 的版本时，`requirements.yml` 里 `type: git` 的 `version:` 写 `v0.13.0`。

**Forgejo role**：每个仓库先建一条发版用的 integration、设变量 `RELEASE_OIDC_AUDIENCE`、给 `v*` 加标签保护，步骤见 `docs/creating-a-role.md`。`.release-notes/`、`scripts/render-git-cliff-notes.sh` 会被删掉；旧版本的说明已经在 `CHANGELOG.md` 里。

自己加过 job 的 workflow，给那些 job 也补上 `timeout-minutes`。

### Changes

#### Features

- **templates**: Collections tag vX.Y.Z and attach SHA256SUMS; Forgejo roles release through a Release PR (b1dde6be) — **BREAKING**
- **templates**: The collection's docker scenarios take their image from .env.yml (3ee7643e)
- **templates**: Time limits on every job, mail when a release fails (#72) (3f4597e1)

#### Bug Fixes

- **templates**: The role release workflow commits CHANGELOG.md as actions-bot (dd549620)
- **templates**: The systemd test containers leave the host's binfmt registrations alone (9a34ed2a)

#### Documentation

- **claude**: Wait on Forgejo CI with fj-wait, not a hand-written loop (63f018e8)
- **claude**: Exit 3 is normal when no workflow's paths match (0b8cf774)
- Trim project instructions to fit the 32 KiB budget (0c897276)

#### Dependencies

- **deps**: Lock file maintenance (4bf827db)
- **deps**: Lock file maintenance (#70) (5c1e9b25)

#### Build and CI

- **release**: Commit CHANGELOG.md as actions-bot (bad8e03d)
- Release through Release PRs, push the builder images with OIDC (577d7ec5)
- Name the image jobs after the image (185ea4f9)

#### Other

- **templates**: Update geerlingguy/docker-debian13-ansible:latest docker digest to 19bf6c5 (cbe352d5)
- **templates**: Update geerlingguy/docker-debian13-ansible:latest docker digest to 8c2ffbd (#68) (45a782be)

## [1.9.0] - 2026-12-07

### Summary

生成的仓库只从模板拿版本：Renovate 改为在脚手架里运行，各仓库通过 `copier update` 升级。这一版带来第一轮依赖升级：

- **生成的仓库不再带 `renovate.json`，`dependency_updates` 问题删掉了。** 仓库里的 Renovate 和模板改的是同一批版本（`pyproject.toml` 的范围、Actions、molecule 镜像、Galaxy 范围），等于两条升级路径，下次 `copier update` 时会冲突。现在只有一条：脚手架接入 Renovate，升级 PR 改模板，经过自测后发版；各仓库 `copier update` 之后再 `uv lock --upgrade`。
- **Galaxy collection 的范围按大版本写**：`>=5,<6`，不再写 `>=5.0.0,<6.0.0`。ansible-galaxy 对两种写法的匹配结果相同，但 Renovate 能把前一种整体换成下一个大版本。
- **默认依赖 community.general 升到 14.x**（`>=14,<15`），它要求 ansible-core ≥ 2.19。`min_ansible_version` 更低的仓库要选旧的大版本：13.x 要求 2.18，12.x 要求 2.17。
- **vagrant 场景不再需要 molecule-plugins#301 的绕行。** molecule-plugins 升到 `>=26.11,<27`，它的 vagrant driver 改用 `community.vagrant.vagrant` 模块，这个 collection 由 molecule 自己安装。`make test-vm` / `make destroy-vm` 去掉了 `ANSIBLE_LIBRARY` 和 `ANSIBLE_FILTER_PLUGINS`，直接用 `molecule test -s vagrant` 也可以。
- **Actions 和工具升级：**
  - 所有 workflow：`actions/checkout` v4 → v7（Node 24）。
  - GitHub workflow：`astral-sh/setup-uv` v6 → v10.4.2。setup-uv 从 v8 起不再发布 `v10` 这样的大版本 tag，所以钉到具体版本。另外 `actions/setup-python` v5 → v7，`amannn/action-semantic-pull-request` v5 → v6。
  - Forgejo 发布 workflow：git-cliff 2.13.1 → 2.14.2。
  - pre-commit-hooks v5.0.0 → v6.0.0（模板用的三个 hook 不受影响）。
  - docker 场景的 `geerlingguy/docker-debian13-ansible` 换成新的 digest。

新的 builder 镜像 `builder/v1.4.0`：uv 0.11 → 0.13，debian 13-slim 和 docker 29-cli 换成新的 digest。镜像里的 Python 不变（3.14.6 和 3.9.25）。

### Upgrade Notes

已生成的 role 和 collection 执行 `uvx copier update --trust --defaults`，然后 `uv lock --upgrade`（vagrant 依赖组的范围变了，CI 用 `uv sync --locked`，不刷新 lock 会失败），把 `uv.lock` 一起提交。

**`renovate.json` 会被删掉。** 仓库接入过 Renovate 的（git.utlas.de 上把 `renovate-bot` 加成了协作者），把 bot 移除，关掉它开的 PR 和 Dependency Dashboard issue。以后版本升级都从脚手架来。

**community.general 的范围不会自动变。** 它是问题的答案，已经记录在 `.copier-answers.yml` 里，update 会沿用记录的值。要换成新的范围，带上完整的答案（`-d` 替换整个列表或映射，原有的其他依赖也要写上）：

```bash
# role
uvx copier update --trust --defaults -d 'galaxy_collections=[{name: community.general, version: ">=14,<15"}]'
# collection
uvx copier update --trust --defaults -d 'collection_dependencies={community.general: ">=14,<15"}'
```

floor 低于 2.19 的仓库保留旧范围，或者选 12.x、13.x。

**Forgejo runner 要能跑 Node 24 的 action。** checkout v7 声明 `using: node24`，太旧的 forgejo-runner 不认。git.utlas.de 的 runner 和 builder 镜像已经验证过。

**builder 镜像要手动换。** `builder_tag` 也记录在答案里，update 不会改。要用新镜像，带上 `-d builder_tag=v1.4.0`。

### Changes

#### Build

- _images_: Update debian:13-slim docker digest to 8aa5a7b

- _images_: Update docker:29-cli docker digest to 4e60c31

- _images_: Update ghcr.io/astral-sh/uv docker tag to v0.13


#### CI

- Renovate updates the templates and the scaffold's own files

- _deps_: Update actions/checkout action to v7

- _deps_: Update docker/login-action action to v4

- _deps_: Update docker/metadata-action action to v6

- _test-template_: A push to main cancels the superseded self-test runs

- _test-template_: Test a candidate builder image before its builder/v* tag


#### Dependencies

- _deps_: Update dependency orhun/git-cliff to v2.14.2

- _deps_: Lock file maintenance


#### Documentation

- _copier_: The default community.general 14.x needs ansible-core 2.19

- _release_: V1.9.0 notes


#### Features

- _copier_: Generated repos take versions from the template alone, without a renovate.json

- _templates_: Galaxy collection ranges by major, >=5,<6


#### Maintenance

- _templates_: Update geerlingguy/docker-debian13-ansible:latest docker digest to edcfde5

- _templates_: Update dependency community.general to v14

- _templates_: Update dependency molecule-plugins to v26

- _templates_: Update pre-commit hook pre-commit/pre-commit-hooks to v6

- _templates_: Update dependency orhun/git-cliff to v2.14.2

- _templates_: Update actions/setup-python action to v7

- _templates_: Update amannn/action-semantic-pull-request action to v6

- _templates_: Update actions/checkout action to v7

- _templates_: Update astral-sh/setup-uv action to v10

- _templates_: Drop the molecule-plugins#301 exports; Renovate tracks the floor venv


## [1.8.0] - 2026-11-14

### Summary

Forgejo runner 的默认 label 换成 `ubuntu-24.04`。vagrant job 的 label 以前写死在模板里，现在改成可配置的问题：

- **`forgejo_runner_label` 默认值从 `ubuntu-latest` 改成 `ubuntu-24.04`**。它用于容器 job（lint、docker molecule、release）。
- **新问题 `forgejo_vagrant_runner_labels`**：vagrant job 的 `runs-on`，取代写死的 `[self-hosted, kvm]`。值是 YAML 列表，默认 `[ubuntu-24.04, privileged]`。只在 `ci_platform` 含 forgejo、且开了 `include_vagrant` 时才问。对应的 runner 必须配置成 privileged 并且能用 `/dev/kvm`，因为 Forgejo 不能在 job 里授予这些权限。
- 脚手架自己的 CI 也改用这两组 label：容器 job 用 `ubuntu-24.04`，`smoke-role-vagrant` 用 `[ubuntu-24.04, privileged]`。
- 新增 `docs/design-principles.md`：生成的 role 和 collection 应遵循的设计原则。

builder 镜像没有变化，继续使用 `builder/v1.3.0`。

### Upgrade Notes

已生成的 role 和 collection 执行 `uvx copier update --trust --defaults` 即可。

**vagrant job 的 runner 会变。** update 会把新问题的默认值写进 `.copier-answers.yml`，vagrant job 从 `[self-hosted, kvm]` 变成 `[ubuntu-24.04, privileged]`。update 之前，先给 privileged runner 配上这两个 label；如果要继续用原来的 label，就带上答案：

```bash
uvx copier update --trust --defaults -d 'forgejo_vagrant_runner_labels=[self-hosted, kvm]'
```

**容器 job 的 label 不受影响。** `forgejo_runner_label` 已经记录在 `.copier-answers.yml` 里，update 会沿用记录的值（比如 `utlas-medium`），不会被新的默认值覆盖。要换成新的默认值，带上 `-d forgejo_runner_label=ubuntu-24.04`。

### Changes

#### CI

- Run the scaffold's own jobs on ubuntu-24.04, the vagrant smoke on [ubuntu-24.04, privileged]


#### Documentation

- The design principles for generated roles and collections

- _release_: V1.8.0 notes


#### Features

- _copier_: Default Forgejo runner labels ubuntu-24.04, a new forgejo_vagrant_runner_labels question


## [1.7.0] - 2026-11-07

### Summary

解决 #26–#30：把两个 collection（eyebrowkang.forgejo_runner、eyebrowkang.sing_box）各自手写的做法收进模板，role 和 collection 都受影响：

- **所有场景共用一份测试变量**（#26）。测试变量放在主场景（docker 场景；关着时是 vagrant 场景）的 `inventory/group_vars/<group>.yml`，各场景的 `molecule.yml` 用 `provisioner.inventory.links` 指向它。docker 场景开着时，vagrant 场景直接用 `../default/` 的 `converge.yml` 和 `verify.yml`，不再各有一份。示例把 marker 路径设成一个和默认值不同的值，`verify.yml` 读同一个变量：converge 证明 role 确实用了这个变量。
- **Forgejo 的 molecule workflow 可以只手动触发**（#27）。新问题 `forgejo_molecule_trigger`：
  - `push`（默认）：推送 main 和手动都会触发，和以前一样；
  - `dispatch`：只能手动触发，每个场景一个布尔输入。Forgejo 可能以字符串传布尔输入，所以 job 两种写法都判断。
- **可选的 arm64 场景**（#28）。新问题 `include_arm64`（默认关）：用系统 libvirt 模拟一台 Debian 13 arm64 虚拟机。
  - 镜像用 URL 加 SHA512 固定，下载后缓存，各仓库共用；
  - 复用主场景的平台名、converge 和测试变量，verify 多一个 `aarch64` 检查；
  - 只在本地用 `make test-arm64` 跑，不进 CI。主机需要 `qemu-system-arm`、`qemu-efi-aarch64` 和 `virt-install`。
- **docker 场景能测出低端口权限问题**（#29）。Docker 默认把容器里的 `net.ipv4.ip_unprivileged_port_start` 设成 0，没有 `CAP_NET_BIND_SERVICE` 的服务也能监听 443，测试照样通过。`create.yml` 把它设回主机的 1024；平台可以用 `sysctls:` 再加别的。`docs/molecule-testing.md` 列出了 docker 场景仍然测不出、要放到 vagrant 场景测的情况。
- **collection 的维护脚本放在 `scripts/`**（#30）。`ansible-test sanity` 不接受 `#!/usr/bin/env python3`，所以脚本不写 shebang，用 `uv run python scripts/<name>.py` 调用。`galaxy.yml` 的 `build_ignore` 加了 `scripts`。

builder 镜像没有变化，继续使用 `builder/v1.3.0`。

### Upgrade Notes

已生成的 role 和 collection 执行 `uvx copier update --trust --defaults` 即可。新问题的默认值不改变现有行为，只有测试变量的位置（#26）会变。

**测试变量挪进 `inventory/group_vars/`。** update 会新增 `inventory/group_vars/<group>.yml`，在 `molecule.yml` 里加上 `links`，删掉 vagrant 场景自己的 `converge.yml`、`verify.yml` 和内联的 `ansible_user`。注意：molecule 看到 `links` 后会**完全忽略** `molecule.yml` 里内联的 `inventory.group_vars` / `host_vars`。场景里自己写过内联变量的，把它们挪进 `inventory/` 下的文件；改过 vagrant 场景 `converge.yml` / `verify.yml` 的，把改动合进 `default` 的那份，或者保留文件并在 `molecule.yml` 里指回它们。

**已经手工做过这些改动的仓库**（eyebrowkang.forgejo_runner、eyebrowkang.sing_box）：update 时带上对应的答案，模板以后就会维护这些文件，不用再手工保留：

```bash
uvx copier update --trust --defaults -d forgejo_molecule_trigger=dispatch -d include_arm64=true
```

模板的 arm64 场景和测试变量文件会和手写的版本冲突，取舍后删掉重复的那份。arm64 的镜像缓存从 `~/.cache/<collection>-molecule` 换成了共用的 `~/.cache/molecule-arm64`，libvirt 基础卷改名为 `molecule-arm64-base-<镜像>`。旧的缓存和基础卷可以删掉（`virsh vol-delete --pool default <旧卷名>`）。

**docker 场景的低端口检查。** update 之后，如果服务以非 root 身份监听 1024 以下的端口、却没有 `CAP_NET_BIND_SERVICE`，docker 场景会开始失败。这是真实主机上本来就会出现的错误，应该修 role，不要改回 sysctl。

### Changes

#### Bug Fixes

- _molecule_: Docker instances refuse unprivileged low ports, like a host


#### CI

- Run the scaffold's own container jobs on utlas-medium


#### Documentation

- _collection_: Maintenance scripts go in scripts/, without a shebang

- _release_: V1.7.0 notes


#### Features

- _molecule_: Every scenario links one inventory of test variables

- _ci_: The Forgejo molecule workflow can run only by hand, per scenario

- _molecule_: An optional arm64 scenario, an emulated VM run locally


## [1.6.1] - 2026-11-05

### Summary

修复三个 CI 和 molecule 问题（#20、#21、#22），role 和 collection 都受影响，collection 的改动更多：

- **collection 的 molecule 直接从工作区解析 collection，不再往 `~/.ansible` 装副本**（#20）。molecule 每条命令前的 prerun 会把被测 collection 装进 `~/.ansible/collections`，工作区一改，这份副本就过时了；ansible-lint 会警告 "Another version ... was found"，并且按 FQCN 解析到旧代码。现在由新增的共享配置 `.config/molecule/config.yml` 处理：
  - 关掉 prerun；
  - 把 collection 所在的目录树放在 `ANSIBLE_COLLECTIONS_PATH` 的最前面，后面接 Ansible 的默认路径；
  - 原来每个场景里重复的 `ANSIBLE_ROLES_PATH` 也挪到这里。
  molecule 会把每个场景的 `molecule.yml` 合并到这份配置上，所以以后新加的场景也会自动生效。
- **molecule 实例不再因为同名而互相删除**（#22）。所有 job 共用宿主机的 Docker daemon（DooD），而实例名是固定的：
  - 生成的 Forgejo `molecule.yml` workflow 加了 `concurrency`，同一个仓库的运行排队执行，不会互相取消；
  - collection 示例场景的实例名带上了 collection 名（`<collection_name>-example-debian13`、`-example-vm`，名字里的 `_` 换成 `-`），不同 collection 之间也不再撞名。
- **删掉 Forgejo workflow 里的 `permissions`**（#21）。Forgejo Actions 会忽略这个字段，写了反而让人以为权限受到了限制。生成的 role 和 collection 的 Forgejo `release.yml` 都去掉了它，`.github/` 下的保持不变。

builder 镜像没有变化，继续使用 `builder/v1.3.0`。

### Upgrade Notes

已生成的 role 和 collection 执行 `uvx copier update --trust --defaults` 即可。

**collection：删一次旧副本。** 以前跑 molecule 留下的副本不会自动消失，ansible-lint 会继续用它：

```bash
rm -rf ~/.ansible/collections/ansible_collections/<namespace>/<name>
```

**collection：`galaxy.yml` 的依赖要写进场景的 `collections.yml`。** prerun 关掉之后，`galaxy.yml` 的 `dependencies` 不再被自动安装，只有各场景 `collections.yml` 里列出的会由 `dependency: galaxy` 安装。模板生成的本来就两边都写了；自己加的依赖，确认每个用到它的场景都列了。

**collection：场景里的 `env`。** update 会删掉各场景 `molecule.yml` 里的 `ANSIBLE_ROLES_PATH`。场景自己额外加的 `env`（比如 `ANSIBLE_PIPELINING`）保持不变，会和共享配置合并。自己设过 `ANSIBLE_COLLECTIONS_PATH` 或 `prerun` 的场景会覆盖共享配置，需要确认是否还需要。

**collection：实例改名。** 示例场景的实例名会变。update 之前创建、还没销毁的实例，先用旧名字销毁（在 update 之前跑 `make destroy`，或者直接 `docker rm -f example-debian13`）。

**Forgejo 的 `release.yml` 和 `molecule.yml`：** 删掉 `permissions`、加上 `concurrency` 这两处改动，在手工改过这两个文件的仓库里可能冲突，取模板一侧即可。

### Changes

#### Bug Fixes

- _ci_: Drop permissions from Forgejo workflows, which Forgejo ignores

- _ci_: Keep molecule runs from clobbering each other's instances

- _collection_: Molecule resolves the collection from the working tree, not a stale copy


#### Documentation

- _release_: V1.6.1 notes


## [1.6.0] - 2026-10-27

### Summary

吸收 eyebrowkang.caddy 0.11.0 代码评审里模板侧的几条，role 和 collection 都受影响：

- **Python 3.14 成为默认版本，builder 镜像改带 3.9 和 3.14**（`builder/v1.3.0`）。镜像不再只有 3.13，而是带 ansible-core 2.21 目标范围（3.9–3.14）的两端。这样 `ansible-test sanity` 的 compile、import 和 `units` 会在最低、最高两个版本上检查模块代码：新语法和新 API 在最低版本上能抓到，被移除的在最高版本上能抓到。共享的 `.python-version` 改成 3.14。
- **生成的 CI 改用 `uv sync --locked`**：`uv.lock` 过期时 CI 直接失败，不再静默地重新解析依赖、测一组没锁定的版本。生成后的步骤里多了一步，提交 `uv.lock`。
- **collection 的制品不再包含 `tests/`**，不管 `include_unit_tests` / `include_plugins` 怎么答。测试可能读制品里没有的文件（比如 `galaxy.yml` 会被换成 `MANIFEST.json`），在装好的 collection 里本来就跑不通；要跑测试，从发布 tag 的 clone 里跑。
- `make check` 的帮助文字写明只能用在已 converge 的实例上：`--check` 也会传给场景自带的 `create.yml` 和 `prepare.yml`，它们在 check mode 下什么都不做，molecule 却记成已完成。
- 生成的 README 的标题 `Development & testing` 改为 `Development and testing`：Forgejo 和 GitHub 式预览给 `&` 算出的锚点不同。

### Upgrade Notes

**Forgejo 仓库要把 `builder_tag` 升到 `v1.3.0`**，和这次 update 一起做：

```bash
uvx copier update --trust --defaults -d builder_tag=v1.3.0
```

`.python-version` 改成 3.14 之后，旧镜像里没有 3.14，uv 会在每次 CI 运行时静默下载一份。所以两者要一起改。

**提交 `uv.lock`。** CI 现在用 `uv sync --locked`，仓库里没有 `uv.lock`，或者它和 `pyproject.toml` 对不上，CI 都会失败。update 之后先本地 `uv sync`，把变化的 `uv.lock` 一起提交。

**collection 的 `galaxy.yml`**：开过 `include_unit_tests` 或 `include_plugins` 的，`build_ignore` 里的 `tests/output` 会换成 `tests`。手工改过这一段的，取模板一侧。

**`make check` 的说明**：在 `Makefile` 里改过 `check` 帮助文字或注释的，这一段会冲突；保留你自己的意思，再加上“只用在已 converge 的实例上”。

### Changes

#### Bug Fixes

- _collection_: The artifact never ships tests/


#### Documentation

- _release_: V1.6.0 notes


#### Features

- _images_: Python 3.14 and 3.9 instead of 3.13

- _templates_: Python 3.14 by default; CI installs the committed uv.lock; make check on converged instances; headings both previews anchor alike


## [1.5.0] - 2026-10-26

### Summary

吸收 eyebrowkang.caddy 开发中的痛点，role 和 collection 都受影响：

- **`min_ansible_version` 去掉 2.19 的上限，默认 `2.21.0`**（即开发工具链的版本），上限改为开发工具链的 ansible-core 2.21.x。collection 高于 2.19 时，生成的 `.ansible-lint` 自动用 `supported_ansible_also` 声明它（ansible-lint 的 meta-runtime 规则只认到 2.19，且只检查 collection 的 `meta/runtime.yml`；role 不需要）。role 仍须 ≥ 2.17.0。
- **新问题 `forgejo_url`**（Forgejo 实例地址）：`builder_registry` 的默认值由它推出；纯 forgejo 的 collection 的 `galaxy.yml` 仓库链接指向它，不再一律指向 GitHub。
- **新问题 `forgejo_runner_label`**：Forgejo 容器 job（lint、docker molecule、release）的 `runs-on`，默认 `ubuntu-latest`；vagrant job 仍是 `[self-hosted, kvm]`。
- **collection 新问题 `include_unit_tests`**：只接 `ansible-test units`（`units` target、CI job、`tests/unit/.gitkeep`、`build_ignore` 收窄到 `tests/output`），不要示例插件。`include_plugins` 隐含它。
- **collection 的变量前缀改为 `<collection>_<role>_`**：示例 role 的变量是 `<collection>_example_marker_path`，collection 的 `.ansible-lint` 跳过 `var-naming[no-role-prefix]`（整条规则一起关掉，前缀约定从此只能靠自觉）。
- 生成的 `verify.yml` 注释示例改用 `service_facts`（原来的 `command: systemctl is-active` 会触发 ansible-lint 的 `command-instead-of-module`）。
- 自测的 update 检查除了 `.rej`，也检查写进文件的冲突标记。

### Upgrade Notes

**冲突的形式。** copier 默认的 `--conflict inline` 把冲突以 `<<<<<<<` / `>>>>>>>` 标记写进文件本身，**不会**生成 `.rej`。所以"没有 `.rej`"不代表合并干净：update 后先检查

```bash
git grep -nE '^(<<<<<<<|>>>>>>>) '
```

YAML 里残留的标记后面的 lint 还能抓到，Makefile、README、`.md` 里的抓不到。

**所有 Forgejo（`forgejo` / `both`）仓库，第一次 update 都带上两个新问题的真实值：**

```bash
uvx copier update --trust --defaults -d forgejo_url=https://git.utlas.de -d forgejo_runner_label=utlas-medium
```

`--defaults` 会把新问题的默认值写进 `.copier-answers.yml`，此后每次 update 都沿用：`forgejo_url` 会变成占位的 `https://git.example.com`，`forgejo_runner_label` 会变成 `ubuntu-latest`。

**哪些文件会冲突、保留哪一侧**（通用规则：把维护交给模板的，取模板一侧；你自己的内容，保留自己一侧）：

- `verify.yml`：删掉或替换过注释示例的仓库，这一段会冲突。**保留自己的一侧**。
- collection 的 `.ansible-lint`：手工加过 `supported_ansible_also` 或 `var-naming[no-role-prefix]` 跳过的仓库会冲突。**取模板一侧**，两者现在由模板生成。
- 打开 `include_unit_tests` 时，手工接过 units 的 collection，其 `Makefile`、`galaxy.yml`、`.forgejo/workflows/lint.yml`（或 `.github/workflows/ci.yml`）里 units 相关的几处会冲突，注释文字和手写的不同。**取模板一侧**，否则接线没有真正交给模板维护。同一文件里其他你自己的改动照常保留；一个冲突块里两者都有时（例如 `build_ignore` 里你自己加的条目紧挨着 units 那一行），手工合并，不要整块取一侧。
- 手工改过 `runs-on` 或 `galaxy.yml` 仓库链接的：带上上面两个 `-d` 后，模板一侧就是你的值，取哪侧都一样。

**collection 打开单测接线**：已有自己插件的 collection 用 `-d include_unit_tests=true`。按上一条解决冲突后，接线就交给模板维护，不必再在本地手工保留。

**`.copier-answers.yml` 里 `min_ansible_version` 高于 2.19 的仓库**（此前手工改过答案）：`copier update` 会用旧版模板和记录的答案渲染比较基准，而旧版的校验器拒绝高于 2.19 的值。只此一次：先把答案文件里的值改成 `2.19.0` 并提交（答案文件开头写着 `NEVER EDIT MANUALLY`，这里是例外），再 update 并带 `-d min_ansible_version=<真实值>`。

**其他：**

- 记录的 `min_ansible_version` 不会自动变：要升到 2.21.0，update 时带 `-d min_ansible_version=2.21.0`。
- 已删掉示例 role 的 collection，update 不会把它生成回来；保留着示例 role 的，变量会被改名为 `<collection>_example_marker_path`。

### Changes

#### Bug Fixes

- _templates_: Verify.yml suggests service_facts, not a command that trips ansible-lint

- _collection_: A generic comment for the var-naming skip

- Follow the review of the v1.5.0 changes

- Follow the user's review of v1.5.0

- The self-test's conflict-marker check under sh -e; correct the include_unit_tests claim


#### Documentation

- Include_unit_tests

- _release_: V1.5.0 notes

- _release_: V1.5.0 - a conflict block may hold both sides

- The enable-unit-tests sentence back after the update that turns units on


#### Features

- _collection_: Include_unit_tests wires ansible-test units without the example plugins

- Ansible-core 2.21 floor by default, Forgejo URL and runner label, collection variable prefix


## [1.4.0] - 2026-08-22

### Summary

collection 的两条发布轨（GitHub→Galaxy 与 Forgejo）改为「先准备、后打 tag」的不可变发布模型，release tag 改用**裸 SemVer**（例如 `0.3.0`，不带 `v`）：

- 发布前本地完成 bump `galaxy.yml` + `make changelog` + commit，然后在该提交上打裸 tag；
- workflow（触发条件 `[0-9]*`）检出 tag 本身并校验（纯 SemVer、与 `galaxy.yml` 版本一致、HEAD 恰为该 tag），构建后发布——不再在 CI 里 bump 版本、不回写分支、不移动 tag；
- Forgejo release body 改取该版本 changelog 的 `release_summary`。

裸 tag 是 collection 生态的主流惯例；且 `ansible-galaxy` 安装 `type: git` 源时把 `version:` 当 git ref 解析，tag 与版本号同名后，消费端才能直接写 `version: "X.Y.Z"` 安装。此前旧模型还有一个隐蔽缺陷：tag 打在 bump 之前的提交上，按 tag 安装得到的 `galaxy.yml` 版本是上一版的——新模型一并修复。

role 的两条发布轨（git-cliff / release-please）与脚手架自身的 `v*` tag 不变。

### Upgrade Notes

仅影响 collection artifact（role 无变化）：

- `copier update --trust` 引入新 workflow 后，发布流程改为：bump `galaxy.yml` → `make changelog` → commit → `git tag X.Y.Z`（不带 `v`）→ push tag。
- 旧的 `v*` tag 保留即可：新触发条件（`[0-9]*`）不匹配它们，不会误触发。不要为旧版本补推裸名 tag（会重复触发发布）。
- 已手工切换到该模型的仓库（operations、restic）update 后这些文件零变更。

### Changes

#### Documentation

- _release_: V1.4.0 notes


#### Features

- Enable vagrant scenario for collections by default

- _collection_: Immutable plain-SemVer release tags for both release tracks


## [1.3.4] - 2026-07-05

### Summary

修复生成的 collection 在本地连续运行测试命令时的一处 lint 误报。

`ansible-test` 会把 junit / coverage 等运行产物写到 `tests/output/`。此前该目录没有进入共享 `.ansible-lint` 的 `exclude_paths`，所以开发者在生成的 collection 中先跑 `make sanity` 或 `make units`，再跑 `make lint` 时，`ansible-lint` 会扫描这些测试产物并失败。CI 每次都是干净 checkout，因此通常不受影响。

本版本把 `tests/output/` 加入共享排除列表。该共享文件会同时渲染到 role 与 collection；对 role 基本是无行为变化，对 collection 则避免本地测试产物污染后续 lint。

### Upgrade Notes

已生成的 role / collection 运行 `copier update --trust` 即可引入本修复。

- 已生成的 collection 建议更新，尤其是会在本地连续运行 `make sanity` / `make units` / `make lint` 的仓库。
- 已生成的 role 可按需更新；该排除项对 role 通常没有实际影响。
- 无需其他配置调整。

### Changes

#### Bug Fixes

- _templates_: Exclude tests/output from ansible-lint


#### Documentation

- _release_: V1.3.4 notes


## [1.3.3] - 2026-06-21

### Summary

修复 v1.3.0 / v1.3.1 引入的 floor 作业的一个并发 bug（**仅影响 Forgejo 托管的 role**）。

在共享的 Forgejo runner 上（DooD = 单个宿主 docker 守护进程），生成的 `docker` 与 `docker-floor` 两个作业**并发**运行，且都用**同名** molecule 实例（且 `recreate: true`）。于是两个作业互相把对方的容器 recreate / 删掉，导致 floor 作业（连带主作业）**稳定失败**（`OCI runtime exec failed: error executing setns process` / `container is not running` / `UNREACHABLE`）。

本版本给 Forgejo 的 `docker-floor` 加 `needs: docker`，让它在主 `docker` 作业（其实例已经 destroy）之后**串行**跑——共享守护进程上不再有并发同名实例。

GitHub 托管的 role **不受影响**（每个作业跑独立 VM + 独立 docker 守护进程，从不共享实例），故 GitHub 的 `molecule-floor` 保持不变。

### Upgrade Notes

已生成的 **Forgejo** role 运行 `copier update --trust` 即引入本修复（floor 作业的增量改动，正常会干净并入）。

- **GitHub role 无需为本版本更新**：它们的 floor 作业本就不受此 bug 影响。
- 若某 Forgejo role **自定义了主 molecule 作业的名字**（不是模板默认的 `docker`，例如改成了 `molecule` 矩阵），更新后需把 `docker-floor` 的 `needs:` 改成对应的作业名。
- 无需其他配置调整。

### Changes

#### Bug Fixes

- _templates_: Serialize the Forgejo docker-floor job after docker (needs:)


#### Documentation

- _release_: V1.3.3 notes


## [1.3.2] - 2026-06-20

### Summary

修复 v1.3.0 / v1.3.1 测试脚手架的几处小问题（不改变已生成 role 的运行行为）：

- `copier.yml` 的 `min_ansible_version` 校验器现在强制下限/上限：**role 须 ≥ 2.17**（docker floor 测试栈用 `community.docker` 5.x，要求 ansible-core ≥ 2.17，且 floor venv 跑 Python 3.12），**两者 ≤ 2.19**（ansible-lint meta-runtime 规则上限）。此前只验 X.Y.Z 格式，填 2.16 能过校验却会生成一个必然失败的 floor 作业——文档定了约束、校验器没拦。
- 示例 `meta/argument_specs.yml` 去掉了那个"死默认"——默认值归 `defaults/main.yml`，spec 只声明类型 / 必填，避免两处同一字面量悄悄 drift（spec 的 `default` 只在变量未定义时才生效，而 `defaults/` 总会定义它）。
- `docs/molecule-testing.md` 第二节按固定 ID 升序整理（原来是 ①②⑥⑦③⑤⑧④⑨），并把 side_effect 示例改成"在现有 `test_sequence` 里**插入** `side_effect → converge`"，而非整段替换（以免丢掉已有的 `destroy` / `syntax`）。

### Upgrade Notes

已生成的 role / collection 运行 `copier update --trust` 即引入本次改动；都是增量，正常会干净并入。

- **已落地的 role（如 garage、litedump）无需为本版本重更**：它们的 floor 已 ≥ 2.17、`argument_specs` 是各自的真实内容，本次改的是模板示例与生成期校验。
- 若某 role 的声明 floor < 2.17，下次 `copier update` 时校验器会**拦下**——把 floor 提到 ≥ 2.17（见 `docs/molecule-testing.md`）。
- 无需其他配置调整。

### Changes

#### Bug Fixes

- _copier_: Enforce min_ansible_version bounds (role >= 2.17, both <= 2.19)

- _templates_: Drop the dead default from the example argument_specs


#### Documentation

- _molecule_: Order section 2 by ID; side_effect inserts, not replaces

- _release_: V1.3.2 notes


## [1.3.1] - 2026-06-20

### Summary

修复 v1.3.0 引入的 floor 作业的一个缺陷。

floor 作业（`molecule-floor` / `docker-floor`）此前用 `uv venv .venv-floor` 建虚拟环境，继承了仓库默认的 Python 3.13。但 ansible-core 低于 2.18 的版本不支持 Python 3.13，导致**声明 `min_ansible_version` < 2.18 的 role 会在 floor 作业里因环境不兼容而假失败**（与 role 代码无关）。脚手架默认 floor 是 2.19，所以一直没暴露，直到有 role 把 floor 调低才触发。

本版本把 floor venv 钉到 **Python 3.12**（兼容 2.16–2.19 全部 floor），并在生成的 GitHub / Forgejo floor 作业和脚手架自测的 `smoke-role-floor` 中同步修复。

### Upgrade Notes

已生成的 role 运行 `copier update --trust` 即引入本修复（floor 作业的增量改动，正常会干净并入）。

- **声明的 `min_ansible_version` 须 ≥ 2.17**：docker 测试栈用 `community.docker` 5.x（`requires_ansible: '>=2.17.0'`），低于此的 floor 无法用 docker 场景验证。请把 floor 调到可测版本，或单独给 floor 作业换更老的 `community.docker`。详见 `docs/molecule-testing.md`。
- 无需其他配置调整。

### Changes

#### Bug Fixes

- _templates_: Pin the floor-test venv to Python 3.12


#### Documentation

- _release_: V1.3.1 notes


## [1.3.0] - 2026-06-20

### Summary

本版本聚焦**生成产物的测试深度**与**模板去重**两块。

测试深度：生成的 role 与 collection 示例 role 不再是"占位骨架"。`verify.yml` 改为从外侧读系统真相（`stat` / `slurp` / `assert`，并附 `command` / `service_facts` 注释示例）而非 `assert: that: [true]`；占位 `tasks/main.yml` 改为管理一个幂等 marker 文件，让 `idempotence` 与 `verify` 有真实状态可断言；新增 `meta/argument_specs.yml` 做输入校验（负向测试入口）；CI 新增 floor 作业，在 role 声明的最低 `min_ansible_version` 上跑 docker 场景；并补上 `make check`（check mode 干跑）与 docker 场景的 `syntax` 步骤。配套新增中文指南 `docs/molecule-testing.md`，讲清完整生命周期、已生成项如何扩展，以及刻意留给文档的进阶模式（side_effect / prepare / cleanup、多场景、多发行版、多主机、负向场景、全 ansible 版本矩阵、testinfra、裸机 bootstrap 限制）。

模板去重：role 与 collection 两套模板中逐字节相同的文件（`.ansible-lint`、`.pre-commit-config.yaml`、`.python-version`、`.copier-answers.yml.jinja`、`renovate.json`，以及 molecule 的 `create.yml` / `destroy.yml`）统一收敛到 `templates/_shared/`，两边用相对软链接引用，并设 `_preserve_symlinks: false` 让 copier 在渲染时跟随软链写出真实文件（生成的产物里不残留任何软链）。机制与"将来如何拆分"记录在 `templates/_shared/README.md`。同时修复 collection 示例 molecule 场景仍停留在 `geerlingguy/docker-debian12-ansible` 的问题，对齐到 role 使用的 `debian13`。

### Upgrade Notes

已生成的 role / collection 不会自动改变；需在对应仓库运行 `copier update --trust` 才会引入本版本内容。

- **去重对已生成产物零影响**：共享文件字节不变。role 端 `copier update` 无任何变更；collection 端仅有 molecule 镜像 `debian12 → debian13` 这一处预期变更。两者均无 `.rej` 冲突。
- **测试深度会改写占位文件**：本版本改写了 `tasks/main.yml`、`verify.yml`、`defaults/main.yml` 并新增 `meta/argument_specs.yml`。若你**尚未改动这些占位文件**，`copier update` 会干净地引入新结构。若你**已把它们替换成真实内容**，三方合并可能在这些文件上产生 `.rej` 冲突——这是预期行为：审阅后保留你自己的实现即可（新的 marker / verify 仅作示例模式）。
- 其余改动（`Makefile` 的 `check` 目标、`test_sequence` 的 `syntax` 步骤、CI 的 floor 作业）均为增量，正常情况下会干净并入。
- 无需额外配置调整。

### Changes

#### Bug Fixes

- _collection_: Pin example molecule image to debian13


#### Documentation

- _molecule_: Add testing guide; note generated test scaffolding

- _release_: V1.3.0 notes


#### Features

- _templates_: Real molecule scenario for generated roles

- _templates_: Validate role inputs via meta/argument_specs.yml

- _templates_: Run generated role CI on its declared ansible-core floor


#### Refactoring

- _templates_: De-duplicate shared files into _shared/ via symlinks


## [1.2.0] - 2026-06-18

### Summary

本版本优化了脚手架自身和 Forgejo role 模板的 git-cliff 发布流程：发布说明现在分为人工维护的 `Summary`、人工维护的 `Upgrade Notes`，以及由 git-cliff 自动生成的 `Changes`。

这样每个版本既能保留面向用户的发布摘要和升级说明，也能继续从提交历史中自动生成可追溯的变更明细。`Changes` 现在也不再完全依赖约定式提交，非规范提交会进入 `Other Changes`，避免重要变更被静默漏掉。

### Upgrade Notes

已生成的 role 不会自动改变；需要在对应 role 中运行 `copier update --trust` 后，新的 Forgejo 发布流程才会进入该 role。

更新后的 Forgejo role 在发布每个 `v*` tag 前，都必须提交匹配的 `.release-notes/<tag>.md` 文件，并包含 `### Summary` 与 `### Upgrade Notes` 两个小节。缺少该文件或小节会让发布 workflow 失败，这是有意设计，用来避免发布时遗漏人工升级说明。

如果某个版本不需要迁移或配置调整，请在 `Upgrade Notes` 中明确写出 `No upgrade steps required.` 或等价说明。

### Changes

#### Documentation

- _scaffold_: Add general copier-update guide; fix the update command

- _release_: V1.2.0 notes


#### Features

- _release_: Support manual git-cliff release notes


## [1.1.0] - 2026-06-17

### Changes

#### Bug Fixes

- _scaffold_: Render collections: [] when galaxy_collections is empty

- _scaffold_: Destroy recorded molecule instances (#10)


#### Features

- _scaffold_: Add reusable setup-repo.sh repo-governance helper


#### Refactoring

- _scaffold_: Drop the per-repo Forgejo Renovate workflow


## [1.0.0] - 2026-06-17

### Changes

#### Bug Fixes

- _scaffold_: Address code-review findings (#1-#8)

- _collection_: Lean changelog dep-group + keep lint green after release

- _collection_: Harden release version parse, Forgejo release id, and renovate token


#### Features

- _scaffold_: Make docker/vagrant molecule scenarios optional for both kinds

- _scaffold_: Add Renovate dependency automation, replacing Dependabot

- _collection_: Scaffold example plugins + ansible-test units (include_plugins)

- _collection_: Add antsibull-changelog release automation (Galaxy + Forgejo)


#### Performance

- _scaffold_: Validate the static renovate.json once, not per variant


#### Refactoring

- _scaffold_: Flatten the conditional molecule job separator


#### Tests

- _scaffold_: Add adversarial free-text self-test variants

- _scaffold_: Smoke-test the declared min ansible-core floor (R6)


## [0.3.0] - 2026-06-16

### Changes

#### Bug Fixes

- _role_: JSON-escape free-text fields into TOML/YAML

- _role_: Gate vagrant Makefile targets on include_vagrant

- _role_: Make lint install Galaxy collections first

- _scaffold_: Enforce Galaxy name pattern for role/namespace/collection

- _scaffold_: Default min_ansible_version to the tested 2.21.0

- _scaffold_: Cap min_ansible_version default at ansible-lint-accepted 2.19.0

- _scaffold_: Generate from HEAD in self-test and local-debug copies

- _collection_: JSON-escape free-text fields into TOML/YAML

- _collection_: Make lint install Galaxy collections first

- _collection_: Pin molecule dependency versions

- _collection_: Exclude dev/test artifacts from the built tarball


#### CI

- _scaffold_: Run docker molecule smoke on PRs


#### Documentation

- _collection_: Fix Makefile sanity help text


#### Features

- _role_: Allow pinning Galaxy collection versions


#### Tests

- _scaffold_: Add update-collection self-test job


## [0.2.0] - 2026-06-16

### Changes

#### Bug Fixes

- _ci_: Runner label [self-hosted, libvirt] -> [self-hosted, kvm]

- _images_: Install dnsmasq-base + iptables explicitly in the vagrant builder

- _vagrant_: Relax libvirt container isolation + route destroy through the #301 workaround

- _vagrant_: Add --init to reap the qemu zombie on teardown (+ job timeout)

- _vagrant_: Reap qemu via a tini subreaper for libvirtd (container.options --init is ignored)

- _vagrant_: Drop ineffective container.options --privileged (Forgejo ignores it)


#### Build

- _images_: Upgrade builder bases to debian 13 + docker 29

- _molecule_: Upgrade default docker test images to debian 13

- _meta_: Declare Debian trixie (13) platform support

- _molecule_: Switch vagrant box to debian/trixie64 (debian 13)

- _images_: Bake tini + container-libvirt qemu.conf into the vagrant image


#### CI

- Auto-resolve the latest builder/v* image tag (drop hardcoded BUILDER_TAG)


#### Documentation

- Finalize vagrant CI + builder-image docs; record one-tag-per-commit convention


#### Features

- _roles_: Update vagrant box default cpus and memory to 1c1g


#### Refactoring

- _vagrant_: Rely on the image's baked tini + qemu.conf (drop runtime setup)


## [0.1.0] - 2026-06-15

### Changes

#### Bug Fixes

- Fix README syntax error


#### Build

- Build with docker/* actions (cleaner, multi-arch, auto-registry)

- Simplify image pushes for the Forgejo registry

- Push with plain docker (schema2), not buildx


#### CI

- Self-test the copier template (lint matrix + molecule smoke)


#### Documentation

- Add CLAUDE.md guidance for Claude Code

- Collection guide, tasks-split convention, release automation

- Fix builder-image build mechanism, tag format, copier source URL

- Reconcile docs with the Phase 2 mechanism changes


#### Features

- _roles_: Containerize vagrant CI + Forgejo tag-release; pin builder images

- Tag-driven releases for the scaffold and versioned builder images


#### Other Changes

- Init

- Update environment.yml

- Update conda dependencies

- Rebuild/uv copier meta repo (#1)

* Replace conda scaffold with uv workspace

Drop environment.yml and the conda activate/deactivate hooks; manage the scaffold's own tooling (copier, pre-commit) with uv via pyproject.toml + uv.lock. Per-role dependency contracts now live in each generated role.

* Add copier role template

Generates self-contained roles: uv dependency groups (dev/vagrant), docker + vagrant molecule scenarios, GitHub + Forgejo CI, Makefile, lint config. The docker scenario uses molecule's built-in delegated driver + community.docker (ansible-core 2.21 compatible), avoiding the broken molecule-plugins[docker].

* Add CI builder images and Forgejo build pipeline

Lean docker-track image + fat vagrant-track image, pushed to the Forgejo registry with immutable tags (force_pull:false safe).

* Rewrite README and add workflow docs

Document the uv/copier/molecule workflow, CI on GitHub vs Forgejo (DooD), and the molecule-plugins/ansible-core 2.21 caveats.

* Harden role-generation UX after Arch verification

- copier _message_after_copy + README/docs make the required 'git init' explicit: the scaffold gitignores roles/*, so molecule can't discover a generated role's scenarios until it is its own git repo (otherwise: 'glob failed').
- Docs: confirm the vagrant scenario works on ansible-core 2.21 (verified via 'make test-vm' on Arch + libvirt).

- Fix molecule collection install + pin builder image tag (#2)

* Fix molecule collection install for generated roles

Molecule resolves dependency.options.requirements-file relative to the role root (CWD), so the docker scenario's community.docker (declared in molecule/default/requirements.yml) was never installed in a fresh CI job, and create.yml's community.docker.docker_container failed. Use molecule's default scenario-collections file instead: a per-scenario collections.yml (auto-detected at the scenario-absolute path), drop the requirements-file override, and keep a roles-only requirements.yml to silence the 'missing roles requirements file' warning. Verified end-to-end with an empty ANSIBLE_COLLECTIONS_PATH.

* Let generated roles pin an immutable builder image tag

The Forgejo runner uses force_pull:false, so a hardcoded :latest goes stale once build-image.yml pushes a new immutable tag, and users could not set the tag without editing generated YAML. Add a builder_tag copier question (default latest; help nudges the immutable YYYYMMDD-<sha> tag) and reference {{ builder_registry }}/ansible-builder:{{ builder_tag }} in the Forgejo lint/molecule workflows.

- Shellcheck support + remotely addressable for copier update (#3)

- Fix Forgejo CI: provide Node.js for actions/checkout

actions/checkout@v4 is a JS action and needs 'node' in the job container.

- build-image.yml ran in 'docker:cli' (Alpine, no node) -> 'exec: node: not found'. Run it in node:20-bookworm (node + git for checkout) and install the docker CLI in a step.
- The builder images (ansible-builder[-vagrant]) had no node either, so roles' lint/molecule jobs that use them would fail checkout the same way -> add nodejs.

Verified locally: the built ansible-builder image has node v18 + git + docker + uv + shellcheck; node:20-bookworm has node v20 + git.

- Install vagrant-libvirt from Debian (no gem build)

- Template ci: install Galaxy collections before ansible-lint

Generated roles' lint job ran ansible-lint without installing collections, so syntax-check couldn't resolve community.docker (molecule create/destroy) or the role's collections. Add an 'ansible-galaxy collection install -r molecule/default/collections.yml' step to the github + forgejo lint jobs.

- Pin test images, drop unused deps, drop top-level requirements.yml

- Add kind=role|collection switch via dynamic _subdirectory

- Role template: pre-commit, .yamllint.yml rename, GitHub release automation

- .pre-commit-config.yaml (uv-local yamllint/ansible-lint hooks + generic mirror)
- rename .yamllint -> .yamllint.yml (matches the reference roles + pre-commit -c)
- release_automation bundle (static files, conditional names, github-gated):
  release-please config+manifest, release.yml (Galaxy import), pr-title.yml,
  dependabot.yml (github-actions + uv)

- Collection template: roles-only scaffold + sanity/molecule CI

galaxy.yml/meta/runtime.yml/example role/CHANGELOG + uv toolchain. Tests:
ansible-test sanity --venv (dodges DooD bind-mount) and molecule on the example
role from extensions/molecule (ANSIBLE_ROLES_PATH short-name resolution). CI uses
the ansible_collections/<ns>/<name> checkout-path trick.


#### Tests

- Cover collections + role release toggle
