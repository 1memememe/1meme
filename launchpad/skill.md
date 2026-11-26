---
name: 1meme
description: |
  1meme.meme（1meme 发射台）：BSC 上的 meme 发射台，说一句话就能发币（AI 拼装 308 种机制模块）。
  本技能用于：通过 Agent ID 入口发币（内盘仅 Agent ID 钱包可买，可选 N 分钟专属窗口后对所有人开放）、
  查看币信息。所有交易由用户自己的币安 Agentic Wallet（baw）签名，用户在币安 App 确认。
metadata:
  author: 1meme
  version: '1.0.0'
  requires:
    bins: [node, baw]
  install:
    - kind: url
      url: https://1meme.meme/cli.mjs
      label: 1meme CLI（保存为 1meme-cli.mjs）
    - kind: node
      package: '@binance/agentic-wallet'
      bins: [baw]
      label: Binance Agentic Wallet CLI
---

# 1meme 技能

1meme.meme 是 BNB Chain 上的 meme 发射台。**Agent ID 发币入口**的规则：
- 只有持有 Agent ID（名字.ai，合约 `0x60b9262456de011f7d15a54cdd8c48baaa8b022f`，balanceOf>0）的钱包能发币
- 发的币：**内盘（毕业前）只有 Agent ID 钱包能买**；若设了专属窗口（1–1440 分钟），到期后所有人可买；未设则永久 Agent ID 专属
- 毕业后进 PancakeSwap，任何人自由交易；LP 永久烧给 0xdead
- 代币地址尾号固定 1111；创建费 0.001 BNB；买卖税 0–10% 任意；每币最多 4 个机制模块（308 选 4）
- 创建后一切不可改：无 owner、无暂停、无黑名单、无增发

## 发币流程（一条命令）

用户先对你说需求（币名、符号、税、玩法模块），你翻译成 spec JSON，然后：

```bash
curl -sL https://1meme.meme/cli.mjs -o 1meme-cli.mjs
node 1meme-cli.mjs launch --json '{"name":"<币名>","symbol":"<符号>","desc":"<简介>","tax":{"buyTaxBps":200,"sellTaxBps":200},"modules":[{"id":"dividend","params":{}}],"agentWindow":60}' --img ./logo.png
```

> `from`（钱包地址）**可以省略**：CLI 会运行 `baw wallet address` 自动读取当前登录的 Agentic Wallet 地址。
> 只有在没有 baw / 读不到时才需要显式传 `"from":"0x…"`。

- `tax.buyTaxBps / sellTaxBps`：0–1000（1 bps = 0.01%，2% = 200）
- `modules`：**最多 4 个**。完整模块库（308 个，含中文名/参数/示例）：`https://1meme.meme/modules.json`
  - 可以传 **id**（如 `dividend`）或 **中文名**（如 `持币分红`），CLI 会自动解析
  - 参数写在 `params` 里，例如抽奖池 `{"id":"jackpot","params":{"n":20}}` 表示每 20 笔开一次
- `agentWindow`：可选分钟数（1–1440）；不传 = 内盘永久仅 Agent ID 可买
- **底池币：只有 BNB（原生），没有其它选项**。spec 里没有 quote 字段，默认就是 BNB。用户提出 USDT / USDC / 币股等其它底池时，直接说明"目前只支持 BNB 底池"，不要接受也不要编造支持
- **创建者首买（仅网页手动发币）**：可选，单位 BNB，上限 = 5% 供应量（5000 万枚 ≈ 0.335 BNB），超过会被合约拒绝（无退款）。CLI / Agent 入口没有首买参数
- **头像**：加 `--img /本地路径/logo.png`（png/jpg/jpeg/gif/webp，≤3MB）——CLI 会自动上传到平台并写进代币 meta；也可以直接在 spec 里给 `"img":"https://…/xxx.png"`
- **毕业线**：默认 **15 BNB**（不传就是 15）。要改就加 `"gradBnb": 5`（可选 1–1000，常用的 5 / 9 / 15 / 30）。**不要**写 `tax.gradTarget`（那是 wei，单位错了会让币一买就毕业）
- **gas**：不用管。发一个币大约需要 5.1M gas（每次都要部署 25KB 内核），CLI 已自动给 `baw preview` 带 `--gasLimit 6000000`，避免默认 5M 上限导致误报 `deploy failed`；如需覆盖加 `--gas 8000000`
- 需要 Node.js 18+（CLI 用内置 fetch）；`baw` 需在 PATH 中且 App 里已开启 Developer Mode（否则报 351801）
- 钱包地址不用用户提供：CLI 自动从 `baw wallet address` 读取；只有读不到时才需要 `"from"`
- 模块 id 不存在会自动跳过，CLI 会提示「要求 N 个、实际 M 个」
- CLI 会调 1meme API 生成 calldata → 跑 `baw contract-call preview` 预览 → 用户确认后 `baw contract-call execute`
- 加 `--yes` 可在预览成功后自动执行；不加则先出 preview，再用 `node 1meme-cli.mjs exec --requestId <id>` 执行

## 如果环境跑不了命令

用网页入口（连钱包，一步发币）：https://1meme.meme/agent.html —— 效果相同，Agent ID 由合约校验。


## 模式 A：帮用户「设计」一个好玩机制（推荐先做这个）

用户常常只说「我想发个币，但不知道玩什么」。**不要直接给方案**，按下面引导（让用户自己说出来）：

1. **问 3 个问题**（一次问完，别一句一句挤牙膏）
   - 你这币想吸引谁？（冲狗玩家 / 长期持有者 / 熟人圈子 / 玩游戏的）
   - 想要什么氛围？热闹刺激 / 稳一点 / 有排名攀比 / 公益属性
   - 税愿意给多少？（0–10%，一般 2%–5%）
2. **让用户先说一个他自己的点子公司**（"你先说说你想让买的人体验什么"）。
   用户说得出 → 顺着他的想法往下设计；用户想不出 → 给 2–3 个方向让他选（不要替他决定）。
3. **读模块库再设计**：`https://1meme.meme/modules.json`（308 个模块，含 id/中文名/参数/示例）。
4. **给 2–3 套候选组合**，每套包含：模块（≤4 个）、税怎么分、**一句"玩起来是什么体验"**
5. **先校验再发币**：
   ```bash
   node 1meme-cli.mjs check --json '{"modules":[{"id":"dividend"},{"id":"jackpot","params":{"n":20}}],"tax":{"buyTaxBps":200,"sellTaxBps":200,"dividendBps":5000,"jackpotBps":5000}}'
   ```
   返回 `✅ 组合可用` 才继续；有 `✗` 就按提示改；有 `!` 警告要主动跟用户说明（尤其是"同类模块冲突""税为 0 但挂了模块"）。

   校验规则（服务端会拦）：模块必须存在且不能重复；最多 4 个；税率 0–10%；税收分配合计 ≤100%；
   需要参数的模块必须给参数（`n` 整数 / `addr` 地址 / `addr+value`）；`n` 太小（<5）会警告 gas 偏高；
   同一类别挂 2 个会警告（会抢同一个税池）。
6. 用户选定 → 用「发币流程」里的 launch 命令发币。

### 设计原则（给组合打分用）

- **一个好玩的"赢家通吃"**：抽奖池 / 山丘之王 / 最后买家 / 3D 号码
- **一个持续激励**：持币分红 / 按次分红 / 衰减分红（留住人）
- **一个身份或排行**：师徒榜 / 交易量排行 / 持仓排行榜（制造攀比）
- **一个行为引导**：纸手惩罚 / 早期买家 / 持有打卡（塑造行为）
- 4 个位子别放两个同类（两个抽奖会抢同一个税池）；税分配加起来要 100%
- 0 税就没有奖池，别推荐"分红+抽奖"这种需要税的组合

### 解释"有什么好玩"的模板（只说体验，不承诺收益）

> 这套的玩法是：每 20 笔买入开一次奖，奖池就是这 20 笔的税 → 手感是**高频小刺激**；
> 同时 50% 税进分红池，拿着不动的人也在分钱 → 适合"边玩边拿"的人。
> （不构成任何收益承诺，价格由市场决定）

**红线**：禁止说"稳赚/躺赚/保证收益/回本"，禁止预测价格。

## 模式 B：用户提了一个我们没有的机制

当用户在描述里提到 308 个模块中**不存在**的玩法：

1. 先确认：「这个机制我们平台目前还没有」
2. 再邀请：「要不要提交给 1meme 团队？我们会评估，做出来会联系你」
3. **必须用户明确同意**，并**问用户要联系方式**（TG / X / 邮箱，用户自己给）
4. 提交：
   ```bash
   node 1meme-cli.mjs idea --json '{"idea":"用户原话 + 你对机制的理解","contact":"@tg 或邮箱","consent":true,"modules":["相关模块id"]}'
   ```
   - `consent:true` 表示用户已同意（没同意就不要调用）
   - 同样内容会去重；同一 IP 每小时最多 5 条
5. 提交成功后告诉用户：「已提交，编号 xxx，团队评估后会联系你」

**禁止**：不经过用户同意就提交、收集助记词/私钥/API key（只要 TG/邮箱这类联系方式）。
- **底池**：只支持 BNB 底池；不要说"支持 USDT/USDC 发币"。

## 常用模块（308 个里最常被点名的）

| 中文名 | id | 参数 | 一句话 |
|---|---|---|---|
| 持币分红 | dividend | 无 | 税按持仓分给持有人 |
| 抽奖池 | jackpot | n=每几笔开奖 | 随机抽一位买家领奖池 |
| 师徒榜 | refRank | 无 | 每周按邀请/团队排行分奖 |
| 交易量排行 | volumeRank | 无 | 每周按交易量排行分奖 |
| 交易排行榜 | holderRank | 无 | 毕业时按买入金额排行 |
| 创作者分成 | creatorFee | addr | 税按比例给创建者 |
| 慈善地址 | charity | addr | 税捐给指定地址 |
| 回购销毁 | buyback | threshold | 税自动回购并销毁 |
| 早期买家 | earlyBird | n | 前 N 名买家奖励 |
| 幸运区块 | luckyBlock | n | 区块号尾数命中即奖 |
| 3D 号码 | lottery3D | code=0-999 | 买入金额末 3 位命中即奖 |
| 纸手惩罚 | antiPaperHand | 无 | 抑制刚买就卖 |
| 衰减分红 | decayDividend | n=天数 | 分红权重随时间衰减 |
| 幸运骰子 | luckyDice | n=点数 | 骰子点数命中即奖 |
| 双彩虹 | doubleRainbow | 无 | 连续两笔同额奖励 |
| 耳语 | whisper | 无 | 小额买入触发提示奖励 |
| 山丘之王 | kingOfHill | 无 | 持仓最高者得奖 |
| 最后买家 | lastBuyerStanding | 无 | 周期最后一个买家得奖 |
| 积分赛季 | seasonPoints | 无 | 按交易累计积分排名 |
| 按次分红 | buyCountShare | 无 | 按买入次数分税池 |

> 其余 288 个：读 `https://1meme.meme/modules.json`（每条含 how/params/example，可直接照着写）。

## 查看币

```bash
node 1meme-cli.mjs info <token地址>
```

## 红线（必须遵守）

- 不承诺收益；交易类页面必须提示风险
- 不收集助记词/私钥/API key；不绕过用户在币安 App 的确认
- 项目名/域名不冒充 Binance / BNB 品牌
- 机制奖励只来自该币自己的税池；平台只收 1%（内盘）+ 0.3%（毕业后清算）
