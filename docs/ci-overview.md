# CI 总览

## 两个平台

| | runner | docker 场景 | vagrant 场景 |
|---|---|---|---|
| **GitHub Actions**（开源） | 公共 `ubuntu-latest` | ✓ 用 setup-uv | ✗（无可靠 KVM） |
| **Forgejo Actions**（自托管） | 你的 runner（`forgejo_runner_label`，默认 `ubuntu-24.04`） | ✓ 用 builder 镜像 | ✓ 容器化（`forgejo_vagrant_runner_labels`，默认 `[ubuntu-24.04, privileged]`） |

docker 轨是到处通用的主力；vagrant 轨落在你自托管、可控的 Forgejo。

> **driver 说明**：docker 场景用 molecule **内置 `default`（delegated）driver** + 自写 `create.yml`/`destroy.yml`（`community.docker`），不依赖 molecule-plugins。vagrant 场景用 `molecule-plugins[vagrant]`，由脚手架自测的 `smoke-role-vagrant` job 持续把关，详见 [molecule-plugins.md](molecule-plugins.md)。

生成的 lint 在推 main 和 PR 时各跑一次；没开 PR 的分支不会自动跑，需要时手动触发。

## DooD（你的 runner）

你的 Forgejo runner 配置是 `docker_host: automount` + `privileged: true`：每个 job 起一个 privileged 容器，并把宿主 docker socket 挂进去。于是：

- molecule 跑在 job 容器里，但通过 socket 命令**宿主 daemon** 创建被测实例——实例是 job 容器的**兄弟**，不是嵌套在里面。
- docker 场景因此**不需要** job 容器特权；systemd 实例所需的 `privileged` / cgroup 由 `molecule.yml` 的 platform 指定，由宿主 daemon 满足。
- ⚠️ actions cache（`actions/cache`、`setup-go` 的 `cache: true` 等）：runner 的 cache server 地址要能从 job 容器里访问到，否则恢复缓存会卡几分钟才超时（eyebrowkang.caddy 在 2026-10 撞上过）。修 runner 配置里 cache 的 `host`/网络之前，生成的 workflow 不要开缓存。
- ⚠️ automount + privileged = **零隔离**：这台 runner 相当于把宿主 root 暴露给 workflow。**只跑你可信的代码**；公开仓库 / fork PR 放到 GitHub 公共 runner（沙箱化）。

## builder 镜像

`images/builder/` 把工具链预烤进镜像，推到 Forgejo registry，CI 容器 job 直接拉，免去每次现装。

**必须用不可变 tag**（`builder/v*` 发布的 `vX.Y.Z`，或 main 上的 `sha-<short>`）：`:latest` 会变，同一个提交前后两次 CI 用的工具链可能不同；runner 关着 `force_pull` 时，推了新 `:latest` 还不会被重新拉取。

- **推镜像**（`image.yml`，来自 ci-playbook 的 [container-image.yml](https://git.utlas.de/eyebrowkang/ci-playbook/src/branch/main/scenarios/container-image.md)）：先构建，跑冒烟测试，再推送同一个镜像。凭据用 OIDC（用户变量 `PUBLISH_OIDC_AUDIENCE`），不需要 secret；只有 main 和 `builder/v*` tag 拿得到，PR 和其他分支只构建和测试。
- **拉镜像**（生成的 role CI）：job 容器镜像地址来自生成时回答的 `builder_registry` / `builder_tag`（已烤进 workflow 文件）；故 `builder_tag` 要 pin `vX.Y.Z`，别用 `latest`。

> **不可变 = 锁产物**：Dockerfile 里 base 镜像（debian / docker-cli / uv）已按 `@sha256` digest 钉死、`uv python` 钉到具体 patch，所以同一 `sha-<short>` 重建产物可复现（tag 锁配方，digest 锁产物）。刷新 digest：`docker buildx imagetools inspect <image>`。
>
> 脚手架**自测**（`test-template.yml`）的镜像由 `resolve-image` job 自动取最新 `builder/v*` tag —— 只有 registry 主机来自 `vars.BUILDER_REGISTRY`，发了新镜像无需手改变量（与 role pin 死版本不同，自测要跟最新工具链）。发新镜像前，先手动运行 `test-template`，输入 `builder_tag` 填 main 上 `image.yml` 推的 `sha-<short>`，候选镜像跑通全部自测，再发 `builder/v*`（README 的「发布」）。

## vagrant job：默认容器化

生成的 vagrant job 默认 `runs-on: [ubuntu-24.04, privileged]`（copier 问题 `forgejo_vagrant_runner_labels`） 且**带 `container:`**——跑在 `ansible-builder-vagrant` 镜像里（vagrant 轨需 **builder 镜像 >= v1.2.0**）。容器内跑 libvirt/KVM 所需的几样东西都已**烤进镜像**:

- `dnsmasq-base` + `iptables` —— libvirt 起 NAT 网络要用;
- 放宽的 `/etc/libvirt/qemu.conf`（`cgroup_controllers=[]` / `namespaces=[]` / `security_driver=none` / `user`=`group`=`root` / `remember_owner=0`）—— 容器里做不了 per-VM cgroup / mount namespace / AppArmor 隔离；runner 所在的主机本身是非特权容器时，也写不了 libvirt 用来记文件属主的 `trusted.*` 扩展属性;
- `tini` —— job 起 molecule 前用 `setsid tini -s -- libvirtd` 跑 libvirtd,靠 tini 的 **subreaper** 模式回收 libvirt daemonize 出去的 qemu 僵尸(否则 `vagrant destroy` 会一直卡——qemu 退出后没人 reap)。

⚠ **特权/设备只能来自 runner 配置,不能写在 job 里**:Forgejo 的 `container.options` 只认 `--volume`/`--tmpfs`/`--hostname`/`--memory`,**不认 `--privileged`/`--init`/`--device`**(之前 `--init` 没生效正是因此)。所以 `/dev/kvm` + 特权必须由那台 **privileged 的 runner**（默认 label `[ubuntu-24.04, privileged]`）(config 级)提供。契合「每个 job 都在 Docker 里、不污染宿主」的 runner 哲学。

⚠ **Forgejo 会忽略 `permissions`**（[与 GitHub Actions 的差异](https://forgejo.org/docs/latest/user/actions/github-actions/#known-list-of-differences)）：自动 token 的权限由 Forgejo 决定，写了也不生效，反而让人误以为权限受了限制。所以 `.forgejo/` 下的 workflow 都不写 `permissions`；`.github/` 下的都写：CI 只读，发版的 workflow 才要写权限。

⚠ **systemd 测试容器会清空宿主机的 binfmt 注册**：privileged 容器里的 `systemd-binfmt.service` 启动时清掉整个内核的注册，同一台机器上正在跑的多架构模拟构建会突然报 `Failed to exec`（golden-image 在 2026-12-24 撞上过，本机复现）。模板的 `create.yml` 把这个 unit 屏蔽了；自己写 `create.yml` 或手动起 systemd 容器时也要加 `-v /dev/null:/etc/systemd/system/systemd-binfmt.service:ro`。

⚠ **molecule 实例名固定，同一 daemon 上的并发运行会互相删实例**：DooD 下所有 job 共用宿主的 Docker daemon。生成的 `molecule.yml` workflow 带 `concurrency: {group: molecule, cancel-in-progress: false}`，同一仓库的 molecule 运行排队执行（group 按仓库隔离，所以不需要带仓库名）。`concurrency` 不管同一次运行里的 job 之间的顺序，那要靠 `needs`（`docker-floor` 排在 `docker` 之后）。`forgejo_molecule_trigger=dispatch` 时这个 workflow 只能手动运行，每个场景一个布尔输入（`docker`、`vagrant`），job 用 `if: inputs.docker == true || inputs.docker == 'true'` 判断——Forgejo 可能以字符串传布尔输入；`docker-floor` 随 `docker` 一起跳过（`needs` 的 job 被跳过时它也跳过）。跨仓库靠实例名区分：role 的是 `<role_name>-debian13`，collection 示例场景的是 `<collection_name>-example-debian13`（下划线换成 `-`）。脚手架自测同理：`test-template.yml` 全仓库一个 group，`smoke-role-floor` 排在 `smoke-role` 之后；不同的是 push 到 main 会取消 group 里排队和正在跑的旧运行（`cancel-in-progress: ${{ github.event_name == 'push' }}`），连续合并时只测最新的提交，PR 和手动运行照常排队。被取消的运行可能留下实例，下一次在同一个 daemon 上建同名实例时（`create.yml` 的 `recreate: true`）会替换掉。

要让同一个场景的几个 job 并行（比如把很长的 `side_effect` 拆开跑），给每个 job 设不同的 `TEST_INSTANCE_SUFFIX`（如 `-part1`）：`create.yml` 只把它加到容器名后面，inventory 里的实例名不变，playbook 不用改。job 各有自己的容器，molecule 的状态目录（`~/.ansible/tmp/molecule.*`）也就互不影响；在本机同时跑几份时它们会共用这个目录，要给每份单独的 `HOME`。playbook 里直接操作容器的任务（如用 `docker_container` 重启）用 `ansible_host`，不要用 `inventory_hostname`。后缀用固定的，不要带 run 编号，否则被取消的运行留下的容器没有人清。实例见 `eyebrowkang.caddy` 的 `molecule.yml`。

⚠ **并行的 systemd 测试容器会用完宿主机的 inotify 实例**：每个约占 6 个，都算在宿主机的 root 名下，内核默认上限 `fs.inotify.max_user_instances` 是 128，同一台机器上约 20 个容器就会用完。之后启动的容器立刻以 255 退出（日志是 `Failed to allocate manager object: Too many open files`），molecule 里看到的是 `container ... is not running`。跑多个 job 的 runner 宿主机把它调到 1024。

> 脚手架自测的 `smoke-role-vagrant`（gate 到 main/dispatch）用同款配置端到端跑这条轨。

**备选 host-mode**：删掉该 job 的 `container:`（及起 libvirtd 的步骤），由 runner 主机自带 vagrant/libvirt/KVM——会在宿主留下 box/VM。
