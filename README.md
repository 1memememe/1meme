# 1meme.meme

**说一句话，就能在链上发一个带机制的 meme 币。**

1meme.meme 是一个自建的 meme 发射台：用户对自己的 AI 描述想要的玩法，AI 读取平台技能包（`skill.md` + 308 个机制模块目录），从模块库里组合出一套可执行的机制，生成发币指令，用户在币安 App 确认即可上链——全程不写代码。

同时，**币安 Agent ID（SPACE ID Agent ID，`name.ai`）是平台唯一的准入身份**：

- 只有持有 Agent ID 的钱包能从 Agent ID 入口发币（链上 `balanceOf > 0` 校验，否则 `revert NeedAgentId()`）；
- 这样发出的币，内盘（毕业前）只有 Agent ID 钱包能买；可设 1–1440 分钟专属窗口，到期自动对所有人开放；
- 任何人可以在链上读代币的 `nftGate` 字段，自行验证一个币是否真的是 Agent ID 专属。

## 主网部署（BSC, chainId 56）

| 合约 | 地址 | BscScan |
|---|---|---|
| 工厂 `LaunchpadV20` | `0x261e62bc6A26103187d9fCD41e0e0E1880DC0970` | [verified](https://bscscan.com/address/0x261e62bc6A26103187d9fCD41e0e0E1880DC0970#code) |
| Agent ID 发币入口 `AgentLauncher` | `0x7914D303b6538D8Caec67Da2533c24C568DEE722` | [verified](https://bscscan.com/address/0x7914D303b6538D8Caec67Da2533c24C568DEE722#code) |
| 内盘门控 `GateController` | `0x29a741A8489D238C5Ca86c4F5B0A8BbA1A56192b` | [verified](https://bscscan.com/address/0x29a741A8489D238C5Ca86c4F5B0A8BbA1A56192b#code) |
| 币安官方 Agent ID | `0x60b9262456de011f7d15a54cdd8c48baaa8b022f` | — |

## 架构

```
contracts/kit/
  KernelV2.sol        每个代币的核心合约（19,690 字节，不可升级）
  LaunchpadV20.sol    工厂：内核白名单 + 模块实现注册表 + 按需创建模块代理
  AgentLauncher.sol   Agent ID 发币入口（校验 balanceOf，组装 calldata，CREATE2 部署）
  GateController.sol  内盘门控（Agent ID 专属 / 定时放开）
  IModule.sol         模块接口
  ModProxy.sol        模块代理（每个代币的每个模块独立存储）
  mod_*.sol           308 个机制模块实现

launchpad/
  index.html app.js   前端（发币 / 交易 / 列表 / 详情）
  i18n.js             中英双语
  skill.md            给 AI 读的技能包（设计引导 + 发币流程 + 红线）
  cli.mjs             命令行工具（生成 calldata，交给用户钱包签名）
  modules.json        308 个模块的机器可读目录

scripts/
  build-v2.mjs        编译内核与模块，产出 initcode
  deploy-web.sh       打包部署前端
```

### 发币流程

1. 用户 → 自己的 AI：一句话描述需求（或从 308 个模块里选组合）
2. AI → 读取 `skill.md` + `modules.json`，生成 spec
3. `cli.mjs launch` → 调后端 `/api/ai/launch-payload` → 得到 `to / value / data / salt / 预测地址`
4. 用户在币安 App 里确认 → 广播
5. `AgentLauncher.launch()` 校验 Agent ID → 调用工厂 `deploy()` → CREATE2 部署代币（地址尾号 `1111`）

## 设计底线（写死在合约里）

- **不可升级**：没有 proxy、没有 owner 可改逻辑
- **无暂停 / 无黑名单 / 无增发**：内核不含这些函数
- **卖出永远可用**：卖出路径没有 `whenNotPaused` 之类的限制
- **LP 永久锁死**：毕业后 LP 直接转到 `0x…dead`
- **平台费上限 1%/笔**，项目税 ≤10%（合约硬约束）
- **创作者首买 ≤5%**（防抢跑）

> 合约目前**未经过第三方审计**。请自行审查源码后再投入真实资金。

## 测试

**2505 个测试全部通过**（Foundry）：

- `contracts/test/` 原有测试 + 不变式测试
- `contracts/test/generated/` —— 308 个模块**批量生成的对抗性测试**（权限对抗 / 重复初始化 / 边界冒烟 / 极端参数 / gas 探针），由 `scripts/gen-module-adversarial-tests.py` 生成

```bash
cd contracts
forge test                            # 全量 2505 个测试
forge test --match-path "test/generated/*"   # 只看模块对抗测试
```

- 安全报告：`launchpad/SECURITY-AUDIT-2026-11-22.md`（Foundry + fuzz + Slither 全量扫描结论）
- `forge-std` 已随仓库提供（`contracts/lib/forge-std`），clone 即可跑

## 构建

```bash
cd contracts && npm install
node ../scripts/build-v2.mjs        # 产出内核/模块 initcode 到 data/*.json
```

## 协议

MIT
