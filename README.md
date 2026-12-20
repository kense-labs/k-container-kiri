# k-container-kiri

K0961 · 原生服务客户端 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

从 kact 提取本机 Kiri 引擎 HTTP 客户端。检查 KiriVersion、镜像 ID 和层标识格式，创建禁用网络的短任务，等待退出、停止和删除，启动失败也请求删除。纯 K 回环服务逐个检查 12 次请求与失败清理，未连接真实虚拟机，未运行外部镜像。只允许本机套接字和本机 TCP。删除失败会显式报错。

## 架构与安装

根门面 [`container_kiri.k`](container_kiri.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import container_kiri;`：

```sh
k add kense-labs/k-container-kiri --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](container_kiri.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：版本字段长度 0 至 130 乘四种 HTTP 状态，再枚举四种生命周期结果、四种删除响应和三个退出状态。共 572 项，校验失败不改写引擎版本或调用方退出码。网络时序仅由端到端用例覆盖。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
