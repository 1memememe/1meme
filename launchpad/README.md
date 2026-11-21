# one.meme

BSC 上的自建发币平台。任何人付 **0.001 BNB** 创建费即可发币，代币自动上联合曲线，
募满 **15 BNB** 自动毕业、建 Pancake 交易对，LP 永久销毁。

- 品牌：`one.meme`（吉祥数 1，logo 为黄底黑字「1」方块）
- 主题：币安黄 `#FCD535` / 币安黑 `#181A20`
- 网络：BSC 主网（chainId 56）

## 机制

| 项 | 值 |
|---|---|
| 总量 | 1,000,000,000 |
| 曲线售卖 | 800,000,000 |
| 虚拟底池 | 5 BNB |
| 毕业阈值 | 15 BNB（真实募集） |
| 手续费 | 买卖各 1%，归 platform |
| 创建者首买上限 | 总量 5%（5000 万枚），超出自动截断并退款 |
| 毕业后 | Pancake `addLiquidityETH`，LP → `0xdead` |

定价（恒定乘积）：`out = y − x·y/(x+qIn)`，`x = 5 + realQuote`，`y = 800M − sold`。

## 目录

```
launchpad/
├── index.html     页面；底部注入 window.NOVA_FACTORY
├── app.js         ethers v6，读链 + 发币 + 买卖
├── style.css      黄黑主题
├── ethers.js      本地 ethers 副本（离线可用）
├── HANDOFF.md     交接文档：现状、地址、待办
└── SECURITY.md    风险清单与上线检查表
```

## 本地运行

```bash
python3 -m http.server 3001 --directory .
# 打开 http://127.0.0.1:3001
```

纯静态，无构建步骤。

## 合约

源码：`../contracts/LaunchpadV2.sol`（solc 0.8.24，`contracts/package.json` 已带 solc 依赖）
当前工厂：`0x0C175701538C4A5EF0702e81B55790dBBc5e040B`（BSC 主网）

重新编译/部署前先读 `SECURITY.md` —— 合约不可升级，改逻辑等于换新工厂。

## 路线图

1. 修合约毕业后买卖的边界问题 → 重部署
2. 前端：网络校验、滑点保护、毕业后引导去 Pancake
3. 测试网跑通 → 主网发测试币
4. 公网部署（Cloudflare Pages）+ 绑域名 `1.meme`
5. 详情页、K 线、排行榜、搜索
