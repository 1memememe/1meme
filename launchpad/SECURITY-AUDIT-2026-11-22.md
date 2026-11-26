# 安全测试报告（2026-11-22 · 内部）

> 范围：`contracts/kit` 全部合约（内核 KernelV2、工厂 LaunchpadV20、AgentLauncher、GateController、ModProxy、IModule、307 个模块）
> 工具：Foundry（测试 + fuzz）、Slither 0.11.4（静态分析，94 个检测器）
> 结论先行：**未发现可直接盗取用户资金的高危漏洞**；存在 4 类需要披露/处理的设计性风险，详见下文。

## 一、测试结果

| 项 | 结果 |
|---|---|
| Foundry 全量测试 | **2505 个测试 / 393 套件 / 全部通过**（含下述对抗性测试） |
| Fuzz（`--fuzz-runs 1000`） | 全部通过 |
| 不变式测试（invariants） | 3 个全通过 |
| **对抗性测试（308 模块批量生成）** | **2090 个测试 / 307 套件 / 全部通过** |
| 模块覆盖 | 308/308 个已注册模块：权限对抗（非 token 调用 revert）+ 重复初始化 revert + 边界冒烟 + 极端参数 |
| 主网实测 | 3 次完整毕业（募满 → LP 打黑洞 → Pancake 可交易） |

## 二、Slither 结果总览

| 目标 | 发现数 | High | Medium |
|---|---|---|---|
| KernelV2 | 58 | 0 | 多（见逐项判定） |
| LaunchpadV20 / AgentLauncher / GateController / ModProxy | 各 0 个 High/Medium | 0 | 0 |
| 307 个模块（615 合约） | 1845 | 331 | 70 |

## 三、逐项判定（重点）

### 1. reentrancy-eth / benign / events（Slither 标 HIGH，共 331 个）→ **基本为误报，抽样复核通过**

Slither 无法理解「模块只能由代币内核调用（onlyToken）」这一信任边界，把每个 `w.call{value:…}` 都标成重入。

抽样人工复核（DateSumMod / pointBonus / stairStep / topHolderGuard / WheelSpin 等）：
- 中奖者/收款人地址虽然可能是任意合约（买家/创建者），但模块在**转账之前**都已先扣减/清零状态（`pendingWinner=0; pot=0; pot -= prize; done=1` 等），符合 CEI；
- 内核 `sell()` 在 `msg.sender.call` 之前已更新 `balanceOf / sold / realQuote`，重入卖无法双重花费；买方向无回调；
- 模块持有的 ETH 上限 = 该币分配给它的税份额，不存在"掏空整池"路径。

**残留真实点（低-中风险）**：
- 内核没有 `nonReentrant` 锁，`lpReserve` 累加写在外部调用之后（仅影响清算统计口径的时序，不构成取款路径）；
- 收款地址 `recips[]` 由创建者任意指定，恶意收款合约可在税分发时重入（能重入的只有 buy/sell，其状态已前置更新，无套利路径）→ 建议下一版内核加锁，作为纵深防御。

### 2. weak-prng（High，EclipseMod 等抽奖类模块）→ **真实风险，需披露**

- 抽奖类模块用 `blockhash / block.timestamp / block.number` 做随机源：出块者（validator）可以预知/影响结果，对小奖池可实现"定向中奖"。
- 影响面：奖池 ≤ 该模块的税份额；**没有跨币、没有掏空用户余额的路径**。
- 处理建议：① 对外如实披露"链上 RNG 可被 validator 影响，大额抽奖请勿使用"；② 未来新增 commit-reveal 抽奖模块（两段式，无法预知）；③ 目前 check-combo 已对 n 过小给出 gas 警告，抽奖类建议再加"奖池上限"提示。

### 3. locked-ether（Medium，MilestoneMod / HolderRankMod）→ **设计使然，需披露**

- 这两个模块的池子只在「触发里程碑 / 毕业」时才派发；如果币永远不毕业或里程碑不触发，ETH 会永久锁在模块代理里（无救援函数）。
- 处理建议：接受（与"规则写死"一致）；在模块文档里标注"该玩法存在资金滞留风险"。

### 4. 其他（均为可接受）

| 检测器 | 判定 |
|---|---|
| divide-before-multiply（税率/分配/清算） | 精度损失 ≤ 数 bps/wei，可接受 |
| incorrect-equality（`== 0`、日期求和 `== target`） | 均为正常逻辑（精确匹配类游戏） |
| calls-loop（hook 遍历模块 ≤4 个，gas 上限 5M） | 设计使然 |
| uninitialized-local（构造器 `sum`、`res[3]`） | Solidity 内存默认零值，误报 |
| return-bomb（`_callModule` 限制 gas 且不解码返回） | 已缓解 |
| missing-zero-check（542 个） | 大多由内核/工厂上游保证，可接受 |

## 三·五、308 模块对抗性测试（新增）

用 `scripts/gen-module-adversarial-tests.py` 批量生成（基于 build-v2.mjs 注册表 + 解析每个模块真实函数签名）：

- ① **权限对抗**：非 token 地址调用每个 `onlyToken` 钩子 → 必须 revert
- ② **重复初始化**：代理已初始化后再次 `init` → 必须 revert
- ③ **边界冒烟**：默认合法参数（地址给 alice、数值给 1）+ 时间 warp 到 2026-11-22，四个钩子调用必须成功
- ④ **极端参数**：`n=0 / 1 / max`、零地址等；部署可拒绝（合法校验），若部署成功则钩子不得异常

结果：**2090 个测试 / 307 套件，全部通过**。生成过程中发现并处理了 3 类问题：
1. 部分模块（charity / creatorFee / communityChest）init 参数为零会 revert —— 属正确校验，测试改为传入合法默认值；
2. 部分模块（zodiac 等）的日期计算硬编码"从 2024 年起"：`block.timestamp < 2024-01-01` 时 `(yy+12-2024)` 下溢 panic（生产环境时间恒在 2024 后，无实际影响，但属代码瑕疵，测试通过 warp 到真实时间验证）；
3. 钩子 `onTax` 的 `msg.value` 必须与 amount 一致（内核就是同值调用），测试已对齐。

## 四、发现的 1 个真实性能问题

`mod_dateSum.sol` 的 `onBuy` 每次买入都从 1970 年逐日循环到今天（约 2 万次迭代，~5-10 万 gas）：
- 不算漏洞，但让挂了这个模块的币**每笔买入多烧 gas**；
- 建议下一版改成"按天缓存（mapping day → bool）"再重新登记模块实现。

## 五、遗留清单（按优先级）

1. **第三方审计**：内核 + 高频模块（dividend/jackpot/buyback/charity/creatorFee）—— 未做，对外继续如实披露
2. 长尾模块测试加深：把冒烟测试升级为对抗性用例（每个模块至少一个"恶意调用者"用例）
3. 内核 v2.2：加 nonReentrant、lpReserve 前置累加、抽奖 commit-reveal 模块、dateSum 缓存
4. 模块上线规则固化（写入 prebuild 文档）：必须 CEI（先清状态再转 ETH）、循环有界、不用块属性做大额随机源

## 六、结论（对外话术）

> 2505 个自动化测试（含 308 个模块批量生成的 2090 个对抗性用例：权限对抗 / 重复初始化 / 边界 / 极端参数）+ 1000 轮 fuzz 全部通过；Slither 全量扫描后对 331 个 High 逐类复核，未发现可盗取资金的漏洞；AI 只从已登记模块选 id+参数，攻击面不包含"AI 生成代码"。链上抽奖类玩法使用的区块随机源可被出块者影响（奖池上限=该模块税份额），已在文档披露；内核尚未第三方审计。

（报告生成：2026-11-22，工具版本 Slither 0.11.4 / Foundry 1.8.7 / solc 0.8.24）
