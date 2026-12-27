# 用 copier update 拉取模板更新

生成出来的 role / collection 都是 **copier 管理的 artifact**（带 `.copier-answers.yml`）。脚手架发新版（打了新的 `vX.Y.Z` tag）后，用 `copier update` 把模板改进**三方合并**回填进已有 artifact。下面这套流程 role 和 collection 通用。

## 前提

- artifact 是**独立 git 仓库**（生成后已 `git init`），且工作树**干净**——`copier update` 拒绝在有未提交改动时跑（`.venv/`、`.ansible/` 等被 gitignore 的不算）。
- `.copier-answers.yml` 里 `_src_path` 指向脚手架的**远程地址**（update 的 clone 源），`_commit` 记录当前模板版本。

## 步骤

```bash
cd <artifact 目录>            # roles/<ns>.<name> 或 collections/ansible_collections/<ns>/<name>
git switch main && git pull   # main 干净且最新
git switch -c chore/copier-update-vX.Y.Z   # 建议开分支走 PR 流程

uvx copier update --trust --defaults
```

- **为什么 `uvx` 而不是 `uv run`**：copier **不在 artifact 的依赖里**，在 artifact 目录跑 `uv run copier` 会找不到。`uvx copier`（= `uv tool run copier`）临时拉起 copier；也可 `uv tool install copier` 一次后直接 `copier update`。
- **`--defaults`**：用 `.copier-answers.yml` 记录的答案、不再交互提问（想逐项确认或改答案就去掉它，回车保留旧值）。
- **`--trust`**：模板带 `_message_after_copy` 等，加上以免被拦。
- copier 默认更新到**最新的 `vX.Y.Z` tag**（非 `v` 开头的 tag 忽略）。脚手架首版发布前、尚无 tag 时，用 `--vcs-ref=HEAD` 跟最新提交。

然后查冲突、验证、提交：

```bash
git grep -nE '^(<<<<<<<|>>>>>>>) '   # 期望无输出：冲突默认以标记写进文件（--conflict inline），不生成 .rej
git diff                      # review；确认 .copier-answers.yml 的 _commit 升到了新版本
uv lock --upgrade             # 在模板给的版本范围内把 uv.lock 刷到最新
uv sync && make lint          # collection 再加 make sanity；都要绿
make test                     # docker molecule（可选，保险）

git add -A && git commit -m "chore: copier update to template vX.Y.Z"
git push -u origin <branch>
# 开 PR：GitHub 用 gh，Forgejo 用 fj。chore: 不触发发版。
```

## 会改动什么

- diff 取决于**自 `_commit` 记录的版本以来模板改了哪些文件**——这是模板可持续回填、选 copier 而非 cookiecutter 的核心价值。
- 你定制过的文件（业务逻辑、被你改过的 `meta` / CI 等）走三方合并：模板没动的地方**保留你的改动**；只有“模板动了、你也动了同一处”才出冲突。copier 默认 `--conflict inline`：冲突以 `<<<<<<<` / `>>>>>>>` 标记写进文件本身，**不会生成 `.rej`**（加 `--conflict rej` 才会）。YAML 里的标记后面的 lint 能抓到，Makefile、README、`.md` 里的抓不到，所以一定要 grep。
- 解决冲突的通用规则：交给模板维护的内容（新开关接进来的接线、模板改了写法的配置）取模板一侧；你自己的内容（改写过的示例、业务相关的文字）保留自己一侧。每个版本发布说明的 Upgrade Notes 会列出该版本容易冲突的文件。
- 同版本（`_commit` 已是最新 tag）跑就是干净 **no-op**。
- 某个改进若你之前已**手动对齐**过（手改正好和新模板一致），那次 update 的 diff 会很小甚至为空——正常。

## 依赖版本

分三类，各有各的升级入口，不会互相冲突：

| 类别 | 例子 | 谁升级 |
|---|---|---|
| 公共依赖 | `pyproject.toml` 的版本范围、Actions、builder 镜像、molecule 的测试镜像和它自己用的 collection、`uv.lock` | 脚手架里的 Renovate 改模板，各仓库通过 `copier update` 拿到（`uv.lock` 用 `uv lock --upgrade` 刷新） |
| 仓库自己的依赖 | collection 装的、测试里用的软件版本（caddy、restic、headscale…） | 仓库自己的 `renovate.json` |
| 运行依赖的版本范围 | `galaxy_collections`、`collection_dependencies` 的答案 | 仓库自己：带上完整的新答案跑 `copier update` |

公共依赖不要在仓库里单独升级，仓库自己的 `renovate.json` 也不要跟踪 molecule 用的 collection：下次 update 时，模板改成的值和你的不一样就会冲突。

**molecule 的测试镜像**（collection）写在根目录的 `.env.yml`（molecule 渲染 `molecule.yml` 时会读它），每个 docker 场景的 platform 都写 `image: ${TEST_IMAGE}`。
自己加的场景也这样写，不要抄一份 digest：脚手架只升级 `.env.yml` 里的那一个。

**仓库自己的 `renovate.json`** 只开 `custom.regex`，这样它碰不到公共依赖：

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "description": "Only the software versions the tests use. Every other version comes from the ansible-development scaffold through copier update.",
  "extends": ["local>renovate/renovate-config"],
  "enabledManagers": ["custom.regex"],
  "semanticCommits": "enabled",
  "customManagers": [
    {
      "customType": "regex",
      "description": "The version the molecule scenarios test",
      "managerFilePatterns": ["/^extensions/molecule/.+/inventory/group_vars/.+\\.yml$/"],
      "matchStrings": [
        "# renovate: datasource=(?<datasource>\\S+) depName=(?<depName>\\S+)\\n\\s*\\w+: \"(?<currentValue>[^\"]+)\""
      ],
      "extractVersionTemplate": "^v(?<version>.*)$"
    }
  ],
  "packageRules": [
    {
      "description": "A new tested version changes the tests only",
      "matchManagers": ["custom.regex"],
      "semanticCommitType": "test"
    }
  ]
}
```

版本旁边写一行 `# renovate: datasource=github-releases depName=caddyserver/caddy`。还要在仓库设置里把 `renovate-bot` 加为协作者（write），
bot 才能开 PR。没有自己的软件版本的仓库（例如 operations）不需要这个文件。

## 注意点

- **别手改 `.copier-answers.yml`**（除非有意改 `_src_path` / `_commit`，或发布说明里写明的一次性例外）——它由 copier 维护。改答案用 update 时的 `-d name=value`。
- **网络**：update 会 clone `_src_path`（远程脚手架仓库）；慢或失败就重试。
- 脚手架自测（`.forgejo/workflows/test-template.yml` 的 `update-role` / `update-collection`）正是跑这套：在 PR base 生成 → update 到 HEAD → 断言无 `.rej`、无冲突标记 → 重新 lint。
