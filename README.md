# k-container-kiri

K0961 · 原生服务客户端 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

从 kact 提取本机 Kiri 引擎 HTTP 客户端。检查 KiriVersion、镜像 ID 和层标识格式，创建禁用网络的短任务，等待退出、停止和删除，启动失败也请求删除。纯 K 回环服务逐个检查 12 次请求与失败清理，未连接真实虚拟机，未运行外部镜像。只允许本机套接字和本机 TCP。删除失败会显式报错。

## 使用与验证

在消费项目运行 `k add kense-labs/k-container-kiri` 和 `k lock`，然后在源码中使用 `import container_kiri;`。

[实现](container_kiri.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

版本字段长度 0 至 130 乘四种 HTTP 状态，再枚举四种生命周期结果、四种删除响应和三个退出状态。共 572 项，校验失败不改写引擎版本或调用方退出码。网络时序仅由端到端用例覆盖。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
