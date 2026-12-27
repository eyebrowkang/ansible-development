# molecule-plugins：docker 不用，vagrant 用

## docker 场景：molecule 内置 driver

docker 场景用 molecule 内置的 `default`（delegated）driver，加上自写的 `create.yml`/`destroy.yml`（`community.docker`），不依赖 molecule-plugins。

当初这样做，是因为 molecule-plugins 25.8 的 docker driver 在 ansible-core 2.21 上，`create.yml` 运行时崩溃（`object of type 'dict' has no attribute 'invocation'`）。26.7.8 已经修复（[molecule-plugins#364](https://github.com/ansible-community/molecule-plugins/pull/364)），但自写的 playbook 一直可用，场景的行为（`sysctls`、systemd 镜像等）也由模板自己决定，所以继续保留，不换回去。

## vagrant 场景：molecule-plugins[vagrant]

vagrant 只能用 `molecule-plugins[vagrant]`，没有 Ansible 原生的替代。版本范围在 `pyproject.toml` 的 `vagrant` 依赖组里（`>=26.11,<27`）。

- driver 的 playbook 调用 `community.vagrant.vagrant` 模块。这个 collection 是 driver 声明的依赖：没有装时，molecule 会在读取场景的 `collections.yml` 之前从 Galaxy 装它。为了不受 Galaxy 停机影响，它写在 vagrant 场景的 `collections.yml` 里（git tag），`make test-vm` 先装好再运行 molecule。
- `make test-vm` 就是装好这个文件之后运行 `molecule test -s vagrant`，`make destroy-vm` 就是 `molecule destroy -s vagrant`。已经装过之后，直接用 molecule 命令也一样。
- 脚手架自测的 `smoke-role-vagrant` job（容器化，只在 main 和手动运行时跑）持续验证这条轨。

## 已解决：molecule-plugins#301

[molecule-plugins#301](https://github.com/ansible-community/molecule-plugins/issues/301)：26.10.12 之前，vagrant driver 的 playbook 调用的 `vagrant` 模块不在 Ansible 的默认搜索路径上，报 `couldn't resolve module/action 'vagrant'`。模板曾在 `test-vm` / `destroy-vm` 里导出 `ANSIBLE_LIBRARY` 和 `ANSIBLE_FILTER_PLUGINS` 绕过。26.10.12 改用 `community.vagrant.vagrant`（[#314](https://github.com/ansible-community/molecule-plugins/pull/314)）后，这两个变量已经删掉；用旧模板生成的仓库 `copier update` 后同样去掉。
