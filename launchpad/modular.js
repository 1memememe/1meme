/* 模块化发币（V19 拼装架构，实验功能） */
const MOD_FACTORY = (window.NET && window.NET.v19) || "0x008ACDd9b294f854f4b504755E33221663E0FEC3";
const FACTORY_ABI_V20 = [
  "function creationFee() view returns (uint256)",
  "function deploy(bytes,bytes,bytes32) payable returns (address)",
  "function tokenCount() view returns (uint256)",
  "function list(uint256,uint256) view returns (address[])",
];
const routerByNet = () => (window.NET && window.NET.chainId === 97)
  ? "0xD99D1c33F9fC3444f8101754aBC46c52416550D1"
  : "0x10ED43C718714eb63d5aA57B78B54704E256024E";
let v2cfg = null;
async function loadV2Config(){
  if (v2cfg) return v2cfg;
  const r = await fetch("/api/v2/config", { cache: "no-store" });
  const j = await r.json();
  if (j && j.ok) v2cfg = j;
  return v2cfg;
}
function encodeInitData(schema, params, account, router){
  const abi = new E.AbiCoder();
  try {
    if (!schema) return "0x";
    if (schema === "uint256") return abi.encode(["uint256"], [BigInt(params && params.n ? params.n : 0)]);
    if (schema === "address") return abi.encode(["address"], [(params && params.addr) || account]);
    if (schema === "(address,uint256)") return abi.encode(["address","uint256"], [(params && params.router) || router, BigInt((params && params.threshold) || 0)]);
    if (schema === "(uint256,uint256)") return abi.encode(["uint256","uint256"], [BigInt((params && params.a) || 0), BigInt((params && params.b) || 6)]);
    if (schema === "(uint256,uint256,uint256)") return abi.encode(["uint256","uint256","uint256"], [BigInt((params && params.a) || 0), BigInt((params && params.b) || 0), BigInt((params && params.c) || 0)]);
    if (schema === "(uint256,uint256,uint256,uint256)") return abi.encode(["uint256","uint256","uint256","uint256"], [BigInt((params && params.a) || 0), BigInt((params && params.b) || 0), BigInt((params && params.c) || 0), BigInt((params && params.d) || 0)]);
  } catch (e) { console.warn("[1meme] initData 编码失败", e); }
  return "0x";
}

const ZERO_ADDR = "0x0000000000000000000000000000000000000000";
// ethers 别名（模块内多个函数都要用，必须在文件顶部定义）
const E = (typeof ethers !== "undefined") ? ethers : (typeof window !== "undefined" ? window.ethers : undefined);
const KERNEL_P = "tuple(uint16 buyTaxBps,uint16 sellTaxBps,uint16 transferTaxBps,uint16 decayDays,uint16 progTaxEndBps,uint16 holdDays,uint16 holdDiscountBps,uint16 maxTxBps,uint16 maxWalletBps,uint16 snipeBlocks,uint256 snipeMaxWei,uint16 referralBps,uint16 moduleBps,uint16 cliffDays,uint16 vestDays,uint16 vestBps,uint64 whitelistUntil,uint256 gradTarget,address[] recips,uint16[] shares,uint16[] moduleShares,uint16 lpBps,uint16 burnBps,uint16 rampDays,uint16 rampStartBps,address nftGate,uint256 burnAtQuote,uint16 burnAtBps)";
const FACTORY_ABI_V19 = [
  "function deploy(bytes code, bytes args, bytes32 salt) payable returns (address)",
  "function platform() view returns (address)",
  "function creationFee() view returns (uint256)",
  "function approved(bytes32) view returns (bool)",
  "function tokenCount() view returns (uint256)",
  "function list(uint256,uint256) view returns (address[])",
];
const MOD_NAMES = {
  bare: "无模块（纯税）",
  holderRank: "交易排行榜",
  dividend: "持币分红",
  jackpot: "抽奖池",
  milestone: "里程碑事件",
  buyback: "回购销毁",
  creatorFee: "创作者分成",
};

let buildsCache = null;

async function loadBuilds() {
  if (buildsCache) return buildsCache;
  const r = await fetch("/api/builds");
  buildsCache = await r.json();
  return buildsCache;
}

function modLabel(b) {
  if (!b.modules.length) return MOD_NAMES.bare;
  return b.modules.map((m) => MOD_NAMES[m] || m).join(" + ");
}

async function renderModularPanel() {
  const box = document.getElementById("modPicker");
  if (!box) return;
  const d = await loadBuilds();
  if (!d.ok) { box.innerHTML = '<p class="hint">模块库暂时不可用</p>'; return; }

  // 场景化：常用 6 个直接给卡片，其余收进"更多组合"
  const PRESETS = [
    { key: "",              icon: "🪙", name: "基础币",       desc: "不带任何模块，只有税" },
    { key: "dividend",      icon: "💰", name: "持币分红",     desc: "税收按持仓分给持有人" },
    { key: "jackpot",       icon: "🎰", name: "抽奖",         desc: "税池累积，每 N 笔开奖" },
    { key: "holderRank",    icon: "🏆", name: "排行榜",       desc: "记录买家，可做榜单活动" },
    { key: "creatorFee",    icon: "👤", name: "创作者分成",   desc: "交易税一部分归创建者" },
    { key: "buyback",       icon: "🔥", name: "回购销毁",     desc: "税自动回购并销毁" },
    { key: "charity",       icon: "💚", name: "慈善",         desc: "税自动捐给指定慈善地址" },
    { key: "earlyBird",     icon: "🥇", name: "早期买家",     desc: "前 N 名按名次分税池" },
    { key: "luckyBlock",    icon: "🍀", name: "幸运区块",     desc: "每 N 个区块开奖退奖池" },
    { key: "priceLadder",   icon: "📈", name: "价格里程碑",   desc: "涨到目标倍数触发彩蛋" },
    { key: "streak",        icon: "📅", name: "持有打卡",     desc: "连续持有 N 天领分红" },
    { key: "volumeRank",    icon: "🏅", name: "交易量排行",   desc: "毕业按成交量分奖池" },
  ];
  const findIdx = (k) => d.builds.findIndex((b) => b.key === k);
  const presetHtml = PRESETS.map((p2, i) => {
    const idx = p2.key ? findIdx(p2.key) : d.builds.findIndex((b) => !b.modules || !b.modules.length);
    if (idx < 0) return "";
    return `<label class="mod-opt preset">
      <input type="radio" name="modCombo" value="${idx}" ${i === 0 ? "checked" : ""}/>
      <span class="mo-ico">${p2.icon}</span>
      <span class="mo-txt"><b>${p2.name}</b><small>${p2.desc}</small></span>
    </label>`;
  }).join("");

  const others = d.builds.map((b, i) => ({ b, i }))
    .filter(({ b }) => b.modules && b.modules.length > 1)
    .map(({ b, i }) => `<label class="mod-opt">
        <input type="radio" name="modCombo" value="${i}"/>
        <span class="mo-name">${modLabel(b)}</span>
      </label>`).join("");

  box.innerHTML = `
    <div class="mod-presets">${presetHtml}</div>
    <details class="mod-more">
      <summary>更多组合（多模块搭配，共 ${d.builds.length} 个）</summary>
      <div class="mod-picker-list">${others || '<p class="hint">暂无</p>'}</div>
    </details>`;
}

/// 从 URL 里取 ?key=dividend+holderRank 并选中对应组合
function preselectFromHash() {
  const m = (location.hash || "").match(/[?&]key=([^&]+)/);
  if (!m) return;
  const want = decodeURIComponent(m[1]);
  const opts = document.querySelectorAll('input[name="modCombo"]');
  try {
    const d = buildsCache;
    if (d && d.builds) {
      const idx = d.builds.findIndex((b) => b.key === want);
      if (idx >= 0 && opts[idx]) opts[idx].checked = true;
    }
  } catch {}
}

function pArray(form) {
  const pct = (v) => Math.round(Number(v || 0) * 100);
  return {
    buyTaxBps: pct(form.buyTax), sellTaxBps: pct(form.sellTax), transferTaxBps: pct(form.transferTax),
    decayDays: Number(form.decayDays || 0), progTaxEndBps: 0, holdDays: 0, holdDiscountBps: 0,
    maxTxBps: 0, maxWalletBps: 0, snipeBlocks: 0, snipeMaxWei: 0n,
    referralBps: 0, moduleBps: pct(form.modulePct), cliffDays: 0, vestDays: 0, vestBps: 0,
    whitelistUntil: 0n, gradTarget: E.parseEther(String(form.grad || 15)),
    recips: [], shares: [],
    // v2 新增能力
    moduleShares: String(form.moduleShares || "").split(",").map((x) => Number(String(x).trim())).filter((n) => Number.isFinite(n) && n > 0),
    lpBps: pct(form.lpPct || 0),
    burnBps: pct(form.burnPct || 0),
    rampDays: Number(form.rampDays || 0),
    rampStartBps: pct(form.rampStartPct || 0),
    nftGate: form.nftGate || ZERO_ADDR,
    burnAtQuote: E.parseEther(String(form.burnAtBnb || 0)),
    burnAtBps: pct(form.burnAtPct || 0),
  };
}

async function createModular() {
  const hint = document.getElementById("modHint");
  const btn = document.getElementById("modCreateBtn");
  try {
    // 主网/测试网都已升级 v2.1：本面板为旧 V19 组合，禁止再发旧版币
    try {
      const cfg0 = await loadV2Config();
      const netKey0 = (window.NET && window.NET.chainId === 56) ? "mainnet" : "testnet";
      if (cfg0 && cfg0[netKey0] && cfg0[netKey0].factory) {
        if (hint) hint.textContent = "已升级 v2.1：请用首页「开始发币」或 AI 发币流程（可选 308 种模块）";
        return;
      }
    } catch (e) {}
    if (!window.ethereum) return (hint.textContent = "请先安装/连接钱包");
    const provider = new E.BrowserProvider(window.ethereum);
    const signer = await provider.getSigner();
    const account = await signer.getAddress();
    const d = await loadBuilds();
    if (!d.ok) return (hint.textContent = "模块库不可用");
    const idx = Number((document.querySelector('input[name="modCombo"]:checked') || {}).value || 0);
    const build = d.builds[idx];

    const form = {
      name: document.getElementById("modName").value.trim(),
      symbol: document.getElementById("modSymbol").value.trim(),
      buyTax: document.getElementById("modBuyTax").value,
      sellTax: document.getElementById("modSellTax").value,
      transferTax: document.getElementById("modTransferTax").value,
      decayDays: document.getElementById("modDecay").value,
      modulePct: document.getElementById("modModulePct").value,
      grad: document.getElementById("modGrad").value,
      jackpotEvery: (document.getElementById("modJackpotEvery") || {}).value,
      milestoneBnb: (document.getElementById("modMilestone") || {}).value,
      buybackBnb: (document.getElementById("modBuyback") || {}).value,
      moduleShares: (document.getElementById("modShares") || {}).value,
      charity: (document.getElementById("modCharity") || {}).value,
      earlyN: (document.getElementById("modEarlyN") || {}).value,
      luckyN: (document.getElementById("modLuckyN") || {}).value,
      pricePct: (document.getElementById("modPricePct") || {}).value,
      streakDays: (document.getElementById("modStreakDays") || {}).value,
    };
    if (!form.name || !form.symbol) return (hint.textContent = "名称和符号必填");

    btn.disabled = true;
    hint.textContent = "准备部署…";

    const abi = new E.AbiCoder();
    // 工厂与平台地址要在构造参数之前拿到（platform 地址是构造参数之一）
    const factory = new E.Contract(MOD_FACTORY, FACTORY_ABI_V19, signer);
    const fee = await factory.creationFee();
    const platformAddr = await factory.platform();
    const P = pArray(form);
    // 构造参数：(name, symbol, meta, creator, platform, router, P)
    const meta = JSON.stringify({ img: (window.__modLogo && window.__modLogo.url) || "", desc: form.desc || "", x: "", tg: "", web: "" });
    // 模块参数：[抽奖频率 N 笔, 里程碑阈值 wei, 回购门槛 wei]
    const mp = [
      BigInt(Math.max(0, Number(form.jackpotEvery || 0))),
      E.parseEther(String(form.milestoneBnb || "1")),
      E.parseEther(String(form.buybackBnb || "0.05")),
      BigInt(String(form.charity || "").toLowerCase().startsWith("0x") ? String(form.charity) : 0),
      BigInt(Math.max(1, Number(form.earlyN || 100))),
      BigInt(Math.max(1, Number(form.luckyN || 100))),
      BigInt(Math.max(100, Number(form.pricePct || 10000))),
      BigInt(Math.max(1, Number(form.streakDays || 7))),
    ];
    const args = abi.encode(
      ["string", "string", "string", "address", "address", "address", KERNEL_P, "uint256[]"],
      [form.name, form.symbol, meta, account, platformAddr,
       ((window.NET && window.NET.chainId === 97) ? "0xD99D1c33F9fC3444f8101754aBC46c52416550D1" : "0x10ED43C718714eb63d5aA57B78B54704E256024E"), P, mp]
    );
    const code = build.bytecode;
    const initHash = E.keccak256(E.concat([code, args]));

    // 挖尾号 1111
    if (window.showBusy) window.showBusy();
    hint.textContent = "";
    let salt = null;
    for (let i = 0; i < 300000; i++) {
      const s = E.toBeHex(BigInt(i) + 1n, 32);
      const addr = E.getCreate2Address(MOD_FACTORY, s, initHash);
      if (addr.toLowerCase().endsWith("1111")) { salt = s; break; }
      if (i % 2000 === 0) await new Promise((r) => setTimeout(r, 0));
    }
    if (!salt) throw new Error("生成地址超时，请重试");

    hint.textContent = "等待钱包确认…";
    const tx = await factory.deploy(code, args, salt, { value: fee });
    hint.textContent = "已提交，等待确认…";
    const rc = await tx.wait();
    // 权威地址：问工厂"最后一个币是谁"（事件解析不可靠）
    let token = null;
    try {
      const cnt = await factory.tokenCount();
      const arr = await factory.list(cnt - 1n, 1n);
      if (arr && arr[0]) token = arr[0];
    } catch {}
    if (!token) {
      const ev = rc.logs.map((l) => { try { return factory.interface.parseLog(l); } catch { return null; } }).filter(Boolean)[0];
      token = ev ? (ev.args.token || ev.args[0]) : null;
    }
    if (window.hideBusy) window.hideBusy();
    hint.innerHTML = `✅ 已创建：<a href="#/t/${token}">${token}</a>`;
    if (token) location.hash = "#/success/" + token;
    btn.disabled = false;
  } catch (e) {
    if (window.hideBusy) window.hideBusy();
    hint.textContent = "失败：" + String(e.shortMessage || e.message).slice(0, 100);
    btn.disabled = false;
  }
}

window.renderModularPanel = renderModularPanel;
window.preselectFromHash = preselectFromHash;
window.createModular = createModular;

/// 供 AI 页调用：按指定组合 + 参数，用 V19 工厂部署一个代币
/// opts = { name, symbol, meta, comboKey, P: {...}, mp: [uint256,...], onStatus }
window.deployV19Token = async function (opts) {
  if (window.LAUNCH_LOCKED) throw new Error("网络繁忙，请稍后再试");
  // 有 v2 配置的链（主网 56 / 测试网 97）→ 优先走注册表 v2.1 引擎
  try {
    const cfg0 = await loadV2Config();
    const netKey0 = (window.NET && window.NET.chainId === 56) ? "mainnet" : "testnet";
    if (cfg0 && cfg0[netKey0] && cfg0[netKey0].factory) return deployV2(opts);
  } catch (e) { console.warn("[1meme] v2 配置不可用，回退 V19", e); }
  const say = (t) => { try { opts.onStatus && opts.onStatus(t); } catch {} };
  if (!window.ethereum) throw new Error("请先连接钱包");
  const provider = new E.BrowserProvider(window.ethereum);
  const signer = await provider.getSigner();
  const account = await signer.getAddress();

  const d = await loadBuilds();
  if (!d.ok) throw new Error("模块库不可用");
  let build = d.builds.find((b) => b.key === (opts.comboKey || "bare"));
  if (!build) build = d.builds.find((b) => !b.modules || !b.modules.length) || d.builds[0];

  const factory = new E.Contract(MOD_FACTORY, FACTORY_ABI_V19, signer);
  const fee = await factory.creationFee();
  const platformAddr = await factory.platform();

  const abi = new E.AbiCoder();
  const p = opts.P || {};
  const P = [
    Number(p.buyTaxBps || 0), Number(p.sellTaxBps || 0), Number(p.transferTaxBps || 0),
    Number(p.decayDays || 0), Number(p.progTaxEndBps || 0), Number(p.holdDays || 0),
    Number(p.holdDiscountBps || 0), Number(p.maxTxBps || 0), Number(p.maxWalletBps || 0),
    Number(p.snipeBlocks || 0), BigInt(p.snipeMaxWei || 0), Number(p.referralBps || 0),
    Number(p.moduleBps || 0), Number(p.cliffDays || 0), Number(p.vestDays || 0),
    Number(p.vestBps != null ? p.vestBps : 10000), BigInt(p.whitelistUntil || 0),
    BigInt(p.gradTarget || E.parseEther("15")),
    p.recips && p.recips.length ? p.recips : [account],
    p.shares && p.shares.length ? p.shares : [10000],
    p.moduleShares || [],
    Number(p.lpBps || 0), Number(p.burnBps || 0), Number(p.rampDays || 0), Number(p.rampStartBps || 0),
    p.nftGate || ZERO_ADDR, BigInt(p.burnAtQuote || 0), Number(p.burnAtBps || 0),
  ];
  const mp = (opts.mp || []).map((x) => BigInt(x));
  const args = abi.encode(
    ["string", "string", "string", "address", "address", "address", KERNEL_P, "uint256[]"],
    [opts.name, opts.symbol, opts.meta || "{}", account, platformAddr,
     ((window.NET && window.NET.chainId === 97) ? "0xD99D1c33F9fC3444f8101754aBC46c52416550D1" : "0x10ED43C718714eb63d5aA57B78B54704E256024E"), P, mp]
  );
  const initHash = E.keccak256(E.concat([build.bytecode, args]));

  say("正在生成地址…");
  let salt = null;
  for (let i = 0; i < 400000; i++) {
    const sk = E.toBeHex(BigInt(i) + 1n, 32);
    const addr = E.getCreate2Address(MOD_FACTORY, sk, initHash);
    if (addr.toLowerCase().endsWith("1111")) { salt = sk; break; }
    if (i % 2000 === 0) await new Promise((r) => setTimeout(r, 0));
  }
  if (!salt) throw new Error("生成地址超时，请重试");

  say("等待钱包确认…");
  const tx = await factory.deploy(build.bytecode, args, salt, { value: fee });
  say("已提交，等待上链…");
  await tx.wait();

  // 权威地址
  let token = null;
  try {
    const cnt = await factory.tokenCount();
    const arr = await factory.list(cnt - 1n, 1n);
    if (arr && arr[0]) token = arr[0];
  } catch {}
  if (!token) throw new Error("已上链但取不到地址，请到 BscScan 查看");

  // 创建者首买：部署者 = creator，直接调 creatorBuy（内核限 5% 上限，超出 revert）
  const firstBuy = (typeof opts.firstBuyWei === "bigint" ? opts.firstBuyWei : (opts.firstBuyWei ? E.parseEther(String(opts.firstBuyWei)) : 0n)) || 0n;
  if (firstBuy > 0n) {
    say("创建者首买…");
    try {
      const t = new E.Contract(token, ["function creatorBuy(uint256) payable returns (uint256)"], signer);
      const b = await t.creatorBuy(0, { value: firstBuy });
      await b.wait();
    } catch (e) {
      console.warn("[1meme] 创建者首买失败（币已创建成功）：", e && (e.shortMessage || e.message));
    }
  }
  return token;
};


/* ---------- v2：注册表模式发币（测试网） ---------- */
async function deployV2(opts){
  const say = (t) => { try { opts.onStatus && opts.onStatus(t); } catch {} };
  const cfg = await loadV2Config();
  const netKey = (window.NET && window.NET.chainId === 56) ? "mainnet" : "testnet";
  const nc = cfg && cfg[netKey];
  if (!nc || !nc.factory) throw new Error((netKey === "mainnet" ? "主网" : "测试网") + " v2 未就绪，请稍后再试");
  if (!window.ethereum) throw new Error("请先连接钱包");
  const provider = new E.BrowserProvider(window.ethereum);
  const signer = await provider.getSigner();
  const account = await signer.getAddress();
  const factory = new E.Contract(nc.factory, FACTORY_ABI_V20, signer);
  const fee = await factory.creationFee();
  const router = routerByNet();
  const abi = new E.AbiCoder();
  const p = opts.P || {};
  const P = [
    Number(p.buyTaxBps || 0), Number(p.sellTaxBps || 0), Number(p.transferTaxBps || 0),
    Number(p.decayDays || 0), Number(p.progTaxEndBps || 0), Number(p.holdDays || 0),
    Number(p.holdDiscountBps || 0), Number(p.maxTxBps || 0), Number(p.maxWalletBps || 0),
    Number(p.snipeBlocks || 0), BigInt(p.snipeMaxWei || 0), Number(p.referralBps || 0),
    Number(p.moduleBps || 0), Number(p.cliffDays || 0), Number(p.vestDays || 0),
    Number(p.vestBps != null ? p.vestBps : 10000), BigInt(p.whitelistUntil || 0),
    BigInt(p.gradTarget || E.parseEther("15")),
    p.recips && p.recips.length ? p.recips : [account],
    p.shares && p.shares.length ? p.shares : [10000],
    p.moduleShares || [],
    Number(p.lpBps || 0), Number(p.burnBps || 0), Number(p.rampDays || 0), Number(p.rampStartBps || 0),
    p.nftGate || ZERO_ADDR, BigInt(p.burnAtQuote || 0), Number(p.burnAtBps || 0),
  ];
  const reqs = [];
  for (const mod of (opts.modules || []).slice(0, 4)) {   // 内核上限：每币最多 4 个模块
    const spec = (cfg.modules || []).find((m) => m.id === mod.id);
    const impl = nc.modules[mod.id];
    if (!spec || !impl) { console.warn("[1meme] 模块无地址:", mod.id); continue; }
    reqs.push({ impl, initData: encodeInitData(spec.initData, mod.params || {}, account, router) });
  }
  const args = abi.encode(
    ["string","string","string","address","address","address", KERNEL_P, "tuple(address,bytes)[]"],
    [opts.name, opts.symbol, opts.meta || "{}", account, nc.platform || account, router, P, reqs]
  );
  const initHash = E.keccak256(E.concat([cfg.kernel.initcode, args]));
  say("正在生成地址…");
  let salt = null;
  for (let i = 0; i < 400000; i++) {
    const sk = E.toBeHex(BigInt(i) + 1n, 32);
    if (E.getCreate2Address(nc.factory, sk, initHash).toLowerCase().endsWith("1111")) { salt = sk; break; }
    if (i % 2000 === 0) await new Promise((r) => setTimeout(r, 0));
  }
  if (!salt) throw new Error("生成地址超时，请重试");
  say("等待钱包确认…");
  const tx = await factory.deploy(cfg.kernel.initcode, args, salt, { value: fee });
  await tx.wait();
  let token = null;
  try {
    const cnt = await factory.tokenCount();
    const arr = await factory.list(cnt - 1n, 1n);
    if (arr && arr[0]) token = arr[0];
  } catch {}
  if (!token) throw new Error("已上链但取不到地址，请到 BscScan 查看");
  return token;
}
