# 有限域契约验证

- 实现提交 `89d1f2dd0b788ed4279e0e82d4a2861f720ea6d4`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为从 kact 提取本机 Kiri 引擎 HTTP 客户端。检查 KiriVersion、镜像 ID 和层标识格式，创建禁用网络的短任务，等待退出、停止和删除，启动失败也请求删除。纯 K 回环服务逐个检查 12 次请求与失败清理，未连接真实虚拟机，未运行外部镜像。只允许本机套接字和本机 TCP。删除失败会显式报错。
- [独立判据及枚举](model.k) 生成 572 个观察值，期望为真的有 130 个，为假的有 442 个。
- 输入边界为版本字段长度 0 至 130 乘四种 HTTP 状态，再枚举四种生命周期结果、四种删除响应和三个退出状态。共 572 项，校验失败不改写引擎版本或调用方退出码。网络时序仅由端到端用例覆盖。
- 契约文件 SHA-256 为 `8c4fd10b40dc29b8a5e8663e38089781866af8fe5f3845d6cc8129552abda591`。

## 结果

```text
states: 1143 generated, 572 distinct, 0 left on queue, depth 2
actions (times enabled): Done=571 Evaluate=571
VERDICT: PASS
states: 1145 generated, 573 distinct, 0 left on queue, depth 2
actions (times enabled): Done=572 Evaluate=572
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if removed != 204` 改为 `if removed == 204` 后，第 525 号观察值出现反例。预期 0，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
