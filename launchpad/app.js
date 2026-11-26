// 1meme.meme 前端 v5
// 动态文案的双语助手：window.getLang() === 'en' 时返回英文
function L(zh, en){ try { return (window.getLang && window.getLang() === "en") ? en : zh; } catch { return zh; } }

const CFG = {
  deployer: "0x2e713546Fc25411dEB8D88cF947aF8B208e3D263",
  impl: "",
  cloneHash: "", factory: window.NOVA_FACTORY, chainId: (window.NET && window.NET.chainId) || 56 };
const RPCS = (window.NET && window.NET.rpcs) || [
  "https://bsc-dataseed.bnbchain.org",
  "https://bsc-dataseed1.bnbchain.org",
  "https://bsc-dataseed2.bnbchain.org",
  "https://bsc-rpc.publicnode.com",
  "https://bsc.publicnode.com",
  "https://binance.llamarpc.com",
];
const ZERO = "0x0000000000000000000000000000000000000000";

/// 只读 provider：任一次调用失败自动换下一个节点。
/// 用 Proxy 包在真实 JsonRpcProvider 外面，保证 ethers 认可它是合法 provider。
function makeFallbackProvider(urls){
  const ps = urls.map((u) => new eth.JsonRpcProvider(u, 56, { staticNetwork: true }));
  let cur = 0;
  return new Proxy(ps[0], {
    get(target, prop) {
      const base = ps[cur];
      const v = base[prop];
      if (typeof v !== "function") return v;
      return async (...args) => {
        let lastErr = null;
        for (let k = 0; k < ps.length; k++) {
          const q = ps[(cur + k) % ps.length];
          try {
            const r = await q[prop].apply(q, args);
            cur = (cur + k) % ps.length;      // 记住当前可用节点
            return r;
          } catch (e) { lastErr = e; }
        }
        throw lastErr;
      };
    },
  });
}

const MULTICALL3 = "0xcA11bde05977b3631167028862bE2a173976CA11";
const MC_ABI = [
  "function aggregate3(tuple(address target,bool allowFailure,bytes callData)[] calls) payable returns (tuple(bool success,bytes returnData)[])",
  "function aggregate(tuple(address target,bytes callData)[] calls) view returns (uint256 blockNumber, bytes[] returnData)",
];

const CFG_TUPLE = "tuple(uint16 buyTaxBps,uint16 sellTaxBps,uint16 decayDays,uint16 maxTxBps,uint16 maxWalletBps,uint16 snipeBlocks,uint256 snipeMaxWei,uint16 buybackBps,uint16 dividendBps,uint16 jackpotBps,uint16 burnBps,uint16 lpBps,uint16 creatorBps,uint16 referralBps,uint16 cliffDays,uint16 lockLpDays,address router,uint16 progTaxEndBps,uint256 burnAtQuote,uint16 burnAtBps,uint16 holdDiscountDays,uint16 holdDiscountBps,uint16 transferTaxBps,uint16 rampDays,uint16 rampStartBps,address nftGate,uint64 whitelistUntil,uint32 jackpotEvery,uint16 vestDays,uint256 gradTarget,address[] recips,uint16[] shares)";
const FACTORY_ABI = [
  `function createToken(string,string,string,address,uint256,bytes32,${CFG_TUPLE}) payable returns (address)`,
  `function predictAddress(string,string,string,address,address,${CFG_TUPLE},bytes32) view returns (address)`,
  "function tokenCount() view returns (uint256)",
  "function list(uint256,uint256) view returns (address[])",
  "function creationFee() view returns (uint256)",
  "function vanityFee() view returns (uint256)",
  "function platform() view returns (address)",
  "function tokenCodeHash() view returns (bytes32)",
  "function deployer() view returns (address)"
];
const TOKEN_ABI = [
  "function recips(uint256) view returns (address)",
  "function shares(uint256) view returns (uint16)",
  "function name() view returns (string)", "function symbol() view returns (string)", "function meta() view returns (string)",
  "function price() view returns (uint256)", "function realQuote() view returns (uint256)", "function sold() view returns (uint256)",
  "function graduated() view returns (bool)", "function balanceOf(address) view returns (uint256)",
  "function quoteBuy(uint256) view returns (uint256)",
  "function claimDividend()",
  "function dividendOf(address) view returns (uint256)",
  "function buyTaxBps() view returns (uint16)",
  "function sellTaxBps() view returns (uint16)", "function totalSupply() view returns (uint256)",
  "function creator() view returns (address)", "function factory() view returns (address)",
  "function gradTarget() view returns (uint256)",
  "function nftGate() view returns (address)",
  "function buy(uint256) payable returns (uint256)", "function buyWithToken(uint256,uint256) returns (uint256)",
  "function sell(uint256,uint256) returns (uint256)", "function approve(address,uint256) returns (bool)",
  "function allowance(address,address) view returns (uint256)", "function quote() view returns (address)"
];
// 列表页只取这 7 个字段（税率/收款人等留给详情页）
const TOKEN_IFACE = new ethers.Interface(TOKEN_ABI);
const LIST_FIELDS = [
  ["name", "string", "?"], ["symbol", "string", ""], ["meta", "string", "{}"],
  ["price", "uint256", 0n], ["realQuote", "uint256", 0n], ["graduated", "bool", false],
  ["gradTarget", "uint256", 15000000000000000000n],
  ["nftGate", "address", "0x0000000000000000000000000000000000000000"],
];

// 底池币分类（对齐 four.meme 的分类思路：主流 / 生态 / 自定义）
// 底池币目录：目前只有原生 BNB。
// 将来要加新底池（USDT/USDC/币股…）：往 QUOTES 加一条即可 —— 但必须先完成内核 v2.3
// （把 VIRTUAL_QUOTE 常量改为构造参数、按 BNB 等值换算），否则非 BNB 底池的起步估值会严重失真。
const QUOTE_CATS = [
  { id: "main",  name: "底池币", nameEn: "Quote token" },
];
const QUOTES = [
  { sym: "BNB",  addr: "0x0000000000000000000000000000000000000000", native: true, cat: "main", hot: true },
];

const SALE = 800000000;
const SALE_E18 = 800_000_000n * 10n ** 18n, VQ_E18 = 5n * 10n ** 18n;
const BPS = 10000n, FEE_BPS = 100n;

let provider, signer, factory, account = "";
let selectedQuote = QUOTES[0], logoCID = "";
let cur = null, curQuote = ZERO, curToken = null, slippage = 5;
// 隐藏的测试币（链上仍存在，只是不展示）。
// 想彻底下架某个币时把地址加进这里；保留的是 1meme/1meme 那个。
const HIDDEN_TOKENS = new Set([
  "0x8b985e8677ccb4a2160afc0f7a9b101426d475df", // 内部测试币 1M TEST
  "0xf6b516b16fcef9cfd15ac8a4de6a814c6c368557", // 内部测试币 1M GRAD
  "0x9daf47797a2fcabe996a8ab2cd62cd4a21f91111".toLowerCase(), // AuthTest（onlyToken 验证）
  "0x39c0a84ee5741fd2f91e4962de6c9532e8931111",
  "0x1338eab9dda3e4e97cdf5b2ab400c7afdde81111",
  "0xafc70d057c0a2f1dac8dcce2cee2a0b701fa1111",
  "0x5ff8c376d659b01ad58136e0acc09ba6cf211111",
  "0x6258e4977237f151e5f9986bfd6fb93947101111",
  "0x144385d2187359ea45222276d836a192a5dd1111",
]);
const PRELAUNCH_TOKENS = [
  "0x8b985e8677ccb4a2160afc0f7a9b101426d475df",
  "0xf6b516b16fcef9cfd15ac8a4de6a814c6c368557",
  "0x3855ec2211de7eaf44586638aad66887821a1111",
  "0x9a68109de3f6a2d224eb72b831ade2d7fd791111",
  "0x260440dda0cc3301f01055d0e4c7542286fb1111",
  "0x870e150cbbe832da2138f75de5aa1b18489b1111",
  "0xf50383bbfba699796c2d978ef895ccd1e19a1111",
  "0x622a304a96124c51e59d2b1244de5065d2481111",
  "0xc9fffb9ac066dc826bdd0879a6d53bc3fe291111",
  "0xdf8942388108ee7d406797ff2e2a27673deb1111",
  "0x9daf47797a2fcabe996a8ab2cd62cd4a21f91111",
  "0x9ab5938d8553f7d34c15446bebc1b298bed21111",
  "0x1a94585fb7274ac29135b5b252379ee9144b1111",
  "0xe3d20ea75ef646360842af9c3d71a1c5808a1111",
  "0x7f1f65985526aee896a80f8a2bdb2b99f6451111",
  "0x20c0f7f1c27f3170cb984409a73cbd651de71111",
  "0x852bb8759c318ada93ca067876baadaa94791111",
  "0x7d8cb6ad0c6732cb664595157e460cb529d61111",
  "0xc5eaf21e2f1ad9fd8bd57709301d920e5d3c1111",
  "0xa9675c43ce6f4ab8bc8ee9b83a6caef109351111",
  "0x39c0a84ee5741fd2f91e4962de6c9532e8931111",
  "0x341697f7c2a935e087ede3dd368c75e616051111",
  "0x1338eab9dda3e4e97cdf5b2ab400c7afdde81111",
  "0xafc70d057c0a2f1dac8dcce2cee2a0b701fa1111",
  "0x5ff8c376d659b01ad58136e0acc09ba6cf211111",
  "0x6258e4977237f151e5f9986bfd6fb93947101111",
  "0x144385d2187359ea45222276d836a192a5dd1111",
];  // 上线前的内部测试币：列表恢复时也不展示
const isHidden = (a) => { const k = String(a || "").toLowerCase(); return HIDDEN_TOKENS.has(k) || PRELAUNCH_TOKENS.includes(k); };

let sortMode = "new", tokensCache = [], searchIndex = [], tradeData = null;   // searchIndex：全部已知代币（含隐藏的测试币），搜索用
let lastAIBuild = null;   // AI 上一次给出的 V19 组合
let lastAIMods = [];      // AI 上一次返回的模块 id 列表
let lastUnsupported = []; // 上次识别为"暂不支持"的机制
let lastUserText = "";    // 最后一次发给 AI 的需求原文
let chartMode = "60";   // 60/300/3600/86400 或 "curve"
let chartMetric = "mc";  // mc=市值, price=单价
let forceManualConnect = false;
let connecting = false;   // 用户主动断开后，下次必须手动确认

const $ = (i) => document.getElementById(i);
const fmt = (n, d = 3) => Number(n).toFixed(d);
const short = (a) => a ? a.slice(0, 6) + "…" + a.slice(-4) : "";
const eth = ethers;
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const safeUrl = (u) => {
  const s2 = String(u || "");
  // 老币的 ipfs 链接 → 走本站代理，避免网关超时
  const m = s2.match(/^https?:\/\/(?:ipfs\.io|dweb\.link|gateway\.pinata\.cloud|cloudflare-ipfs\.com)\/ipfs\/([A-Za-z0-9]+)/i);
  if (m) return "/ipfs/" + m[1];
  // 全部输出统一转义：链上 meta 任意可填，杜绝属性逃逸 XSS
  if (s2.startsWith("/img/")) return esc(s2);
  return /^https?:\/\//i.test(s2) ? esc(s2) : (s2.startsWith("/") ? esc(s2) : "");
};
let bnbUsd = 0;

async function loadBnbUsd(){
  try {
    const r = await fetch("/api/bnbprice", { cache: "no-store" });
    const j = await r.json();
    if (j && j.usd > 0) bnbUsd = Number(j.usd);
  } catch {}
}

const SUB = ["₀","₁","₂","₃","₄","₅","₆","₇","₈","₉"];

// 美元金额：$4.4K / $1.2M
function usdShort(bnbAmount){
  if (!bnbUsd) return null;
  const v = Number(bnbAmount) * bnbUsd;
  if (!isFinite(v)) return null;
  if (v >= 1e9) return "$" + (v / 1e9).toFixed(2) + "B";
  if (v >= 1e6) return "$" + (v / 1e6).toFixed(2) + "M";
  if (v >= 1e3) return "$" + (v / 1e3).toFixed(1) + "K";
  if (v >= 1) return "$" + v.toFixed(2);
  if (v >= 0.01) return "$" + v.toFixed(4);
  return "$" + v.toPrecision(2);
}

// 单价：优先美元，用 0.0₆625 写法
function dispPrice(bnbPrice){
  const p = Number(bnbPrice);
  if (bnbUsd) return "$" + fmtPrice(p * bnbUsd).replace(/^0\./, "0.");
  return fmtPrice(p) + " BNB";
}

function dispMoney(bnbAmount){
  const u = usdShort(bnbAmount);
  return u || fmtPrice(Number(bnbAmount)) + " BNB";
}
function fmtPrice(p){
  if (!isFinite(p) || p <= 0) return "0";
  if (p >= 0.01) return p.toFixed(4);
  if (p >= 0.0001) return p.toFixed(8).replace(/0+$/, "");
  const s18 = p.toFixed(18);
  const m = s18.match(/^0\.(0+)(\d{1,4})/);
  if (!m) return p.toExponential(3);
  const zeros = m[1].length;
  const sub = String(zeros).split("").map((d) => SUB[Number(d)]).join("");
  return `0.0${sub}${m[2]}`;
}
const fmtTime = (ts) => ts ? new Date(ts * 1000).toLocaleString("zh-CN", { year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit", hour12: false }) : "—";
const quoteSym = (addr) => (QUOTES.find((q) => q.addr.toLowerCase() === String(addr).toLowerCase()) || {}).sym || "代币";

/* ---------- 背景 ---------- */
(function bg(){
  const cv = $("bg"), ctx = cv.getContext("2d");
  let W, H, pts = [];
  const fit = () => { cv.width = W = innerWidth; cv.height = H = innerHeight; };
  fit(); addEventListener("resize", fit);
  for (let i = 0; i < 70; i++) pts.push({ x: Math.random()*W, y: Math.random()*H, vx: (Math.random()-.5)*.35, vy: (Math.random()-.5)*.35, r: Math.random()*1.6+.4 });
  (function loop(){
    ctx.clearRect(0,0,W,H);
    for (const p of pts){ p.x+=p.vx; p.y+=p.vy;
      if (p.x<0||p.x>W) p.vx*=-1; if (p.y<0||p.y>H) p.vy*=-1;
      ctx.beginPath(); ctx.arc(p.x,p.y,p.r,0,6.283); ctx.fillStyle="rgba(24,26,32,.35)"; ctx.fill(); }
    for (let i=0;i<pts.length;i++) for (let j=i+1;j<pts.length;j++){
      const a=pts[i], b=pts[j], d=Math.hypot(a.x-b.x,a.y-b.y);
      if (d<130){ ctx.strokeStyle=`rgba(24,26,32,${(1-d/130)*.12})`; ctx.beginPath(); ctx.moveTo(a.x,a.y); ctx.lineTo(b.x,b.y); ctx.stroke(); } }
    requestAnimationFrame(loop);
  })();
})();

/* ---------- 初始化 ---------- */
// 手动发币页的说明（含加粗与链接，逐字翻译会错位，所以整段按语言渲染）
function renderManualHint() {
  const el = $("manualHint");
  if (!el) return;
  el.innerHTML = L(
    '手动发币是<b>纯净代币</b>：0 税、0 机制，<b>不可添加任何机制</b>，只有平台 1% 手续费。<br/>想要玩法（分红/回购/抽奖/排行等），请用 <a href="/agent.html">Agent ID 发币</a>（需要持有「名字.ai」）。',
    'Manual launch makes a <b>plain token</b>: 0% tax, no mechanics — <b>mechanics cannot be added</b>. Only the 1% platform fee.<br/>Want mechanics (dividends, jackpots, rankings…)? Use <a href="/agent.html">Agent ID launch</a> — requires a name.ai.'
  );
}

// 组合数：从 n 个模块里任选 1–4 个的组合总数（C(n,1)+C(n,2)+C(n,3)+C(n,4)）
function combosOf(n) {
  const C = (a, b) => { let r = 1; for (let i = 1; i <= b; i++) r = r * (a - b + i) / i; return Math.round(r); };
  if (!Number.isFinite(n) || n <= 0) return 0;
  return C(n, 1) + C(n, 2) + C(n, 3) + C(n, 4);
}

// 用真实模块数刷新首页大数字（模块库持续增加时数字自动变大）
async function refreshComboStat() {
  const big = $("stCombos"), small = $("stModCount");
  if (!big) return;
  try {
    const r = await fetch("/api/v2/modules", { cache: "no-store" });
    const j = await r.json();
    const n = j && Array.isArray(j.modules) ? j.modules.length : 0;
    if (n > 0) {
      big.textContent = combosOf(n).toLocaleString("en-US");
      if (small) small.textContent = String(n);
      const hint = $("combosHint");
      if (hint) hint.innerHTML = L(
        '从 <em>' + n + '</em> 个机制模块里任选 1–4 个 · 机制库持续更新，数字还在涨',
        'Choose 1–4 of <em>' + n + '</em> modules · the library keeps growing, so the number keeps rising'
      );
    }
  } catch {}
}

async function init(){

  wireNetToggle();
  provider = makeFallbackProvider(RPCS);
  window.addEventListener("hashchange", route);
  route();   // 先按 URL 显示正确页面（避免先闪主页再跳转的中间态）
  try { await provider.getBlockNumber(); } catch (e) { console.warn("[1meme] 所有 RPC 都不可用", e); }
  factory = new eth.Contract(CFG.factory, FACTORY_ABI, provider);
  try {
    const d = await factory.deployer();
    if (d && d !== ZERO) {
      CFG.deployer = d;
      const dep = new eth.Contract(d, ["function impl() view returns (address)"], provider);
      CFG.impl = await dep.impl();
      CFG.cloneHash = await factory.tokenCodeHash();
    }
  } catch (e) { console.warn("读取部署器失败", e); }
  try { $("feeText").textContent = eth.formatEther(await factory.creationFee()); } catch {}
  await loadBnbUsd();
  setInterval(loadBnbUsd, 300000);
  try { platformAddr = await factory.platform(); } catch {}
  const selfCheck = frontendSelfCheck();
  if (!selfCheck.ok) {
    console.error("[1meme] 前端编码自检失败:", selfCheck.error);
    if ($("createBtn")) { $("createBtn").disabled = true; $("createBtn").textContent = "创建功能暂不可用"; }
    if ($("createHint")) $("createHint").textContent = "前端编码自检失败：" + selfCheck.error;
    if (window.toast) toast("创建功能自检失败，请联系客服", "err");
  } else {
    console.log("[1meme] 前端编码自检通过");
  }
  renderQuotes();
  // 税率小按钮：点选 → 写隐藏 input → 刷新
  function bindTaxChips(groupId, inputId) {
    const g = $(groupId), inp = $(inputId);
    if (!g || !inp) return;
    g.querySelectorAll("button").forEach((b) => {
      b.onclick = () => {
        g.querySelectorAll("button").forEach((x) => x.classList.toggle("on", x === b));
        inp.value = b.dataset.v;
        inp.dispatchEvent(new Event("change", { bubbles: true }));
      };
    });
    // 初始同步
    const cur = g.querySelector("button.on");
    if (cur) inp.value = cur.dataset.v;
  }

  // 税率变化：刷新税收去向
  if (!window.taxSelectBound) {
    window.taxSelectBound = true;
    ["mBuyTax","mSellTax"].forEach((id) => {
      const el = $(id);
      if (!el) return;
      el.addEventListener("change", () => {
        renderTax();
        if (typeof renderModSummary === "function") { try { renderModSummary(); } catch {} }
      });
    });
  }

  // 模块占比变化 → 立即刷新"剩余可分配"提示
  if (!window.refreshTaxHintBound) {
    window.refreshTaxHintBound = true;
    ["mBuyback","mDividend","mJackpot","mLp","mCreator","mRef"].forEach((id) => {
      const el = $(id);
      if (el) { el.addEventListener("input", () => renderTax()); el.addEventListener("change", () => renderTax()); }
    });
  }

  // 交易销毁上限 10%（合约限制），输入超了立刻纠正
  if (!window.burnClampBound) {
    window.burnClampBound = true;
    const el = $("mBurn");
    if (el) {
      el.addEventListener("change", () => {
        const v = Number(el.value) || 0;
        if (v > 10) { el.value = "10"; if ($("createHint")) $("createHint").textContent = "交易销毁最高 10%（合约限制），已自动改为 10%"; }
      });
    }
  }

  bindTaxChips("gradChips", "mGrad");

  // 默认把接收地址填成当前钱包（可改）
  if (account && taxRows.length === 1 && !taxRows[0].addr) taxRows[0].addr = account;
  if ($("taxAdd")) $("taxAdd").onclick = () => { if (taxRows.length < 5) { taxRows.push({ addr: "", pct: 0 }); renderTax(); } };
  renderTax();

  $("createBtn").onclick = createManualV2;
  vanityOk = await checkVanitySupport();
  const rf = $("refresh"); if (rf) rf.onclick = loadTokens;   // 列表已从首页移除时该按钮不存在
  $("connect").onclick = onWalletClick;
  $("wmDisconnect").onclick = disconnect;
  $("wmSwitch").onclick = switchWallet;
  $("wmProfile").onclick = () => { $("walletMenu").classList.add("hidden"); if (account) location.hash = "#/u/" + account; };
  $("walletClose").onclick = () => $("walletModal").classList.add("hidden");
  $("walletModal").onclick = (e) => { if (e.target.id === "walletModal") $("walletModal").classList.add("hidden"); };
  const cvs = $("tpChart");
  if (cvs) {
    cvs.addEventListener("wheel", (e) => {
      e.preventDefault();
      const f = e.deltaY < 0 ? 0.8 : 1.25;
      chartZoom = Math.max(12, Math.min(3000, Math.round(chartZoom * f)));
      manualZoom = true;
      drawTokenChart();
    }, { passive: false });

    let dragging = false, lastX = 0;
    cvs.addEventListener("mousedown", (e) => { dragging = true; lastX = e.clientX; cvs.style.cursor = "grabbing"; });
    window.addEventListener("mouseup", () => { dragging = false; if (cvs) cvs.style.cursor = "grab"; });
    window.addEventListener("mousemove", (e) => {
      if (!dragging) return;
      const slot = cvs.__slot || 10;
      const dx = e.clientX - lastX;
      if (Math.abs(dx) < 1) return;
      lastX = e.clientX;
      chartPan += Math.round(dx / slot);
      manualZoom = true;
      drawTokenChart();
    });
    cvs.style.cursor = "grab";
  }

  document.querySelectorAll("[data-metric]").forEach((b) => b.onclick = () => {
    chartMetric = b.dataset.metric;
    document.querySelectorAll("[data-metric]").forEach((x) => x.classList.toggle("on", x === b));
    drawTokenChart();
  });
  document.querySelectorAll("#chartTabs [data-k]").forEach((b) => b.onclick = () => {
    chartMode = b.dataset.k;
    chartPan = 0;
    manualZoom = false;
    if (DEFAULT_ZOOM[chartMode]) chartZoom = DEFAULT_ZOOM[chartMode];
    document.querySelectorAll("#chartTabs button").forEach((x) => x.classList.toggle("on", x === b));
    drawTokenChart();
  });
  if ($("tpClaim")) $("tpClaim").onclick = claimDividend;
  document.querySelectorAll("[data-ptab]").forEach((b) => b.onclick = () => {
    pfTab = b.dataset.ptab;
    document.querySelectorAll("[data-ptab]").forEach((x) => x.classList.toggle("on", x === b));
    if (curProfileAddr) history.replaceState(null, "", "#/u/" + curProfileAddr + "/" + pfTab);
    renderProfileBody();
  });
  $("pfFollowBtn").onclick = async () => {
    const on = !isFollowedCache;
    try {
      await apiFollow(curProfileAddr, on);
      isFollowedCache = on;
      $("pfFollowBtn").textContent = on ? "已关注" : "关注";
      toast(on ? "已关注 " + short(curProfileAddr) : "已取消关注", "ok");
      loadProfile(curProfileAddr);
    } catch (e) { toast(e.message || "操作失败", "err"); }
  };
  $("tpFav").onclick = () => {
    const on = toggleFav(cur);
    $("tpFav").textContent = on ? "★" : "☆";
    $("tpFav").title = on ? "已收藏" : "收藏";
    toast(on ? "已收藏" : "已取消收藏", "ok");
  };
  $("pfEditBtn").onclick = () => $("pfEditPanel").classList.toggle("hidden");
  $("pfSave").onclick = saveProfile;
  $("pfAvatarInput").onchange = () => { const f = $("pfAvatarInput").files[0]; if (f) $("pfEditHint").textContent = "已选择：" + f.name; };
  document.addEventListener("click", (e) => { if (!e.target.closest(".wallet")) $("walletMenu").classList.add("hidden"); });

  document.querySelectorAll(".filter").forEach((b) => b.onclick = () => {
    sortMode = b.dataset.sort;
    document.querySelectorAll(".filter").forEach((x) => x.classList.toggle("on", x === b));
    renderList();
  });
  document.querySelectorAll(".tab").forEach((b) => b.onclick = () => {
    document.querySelectorAll(".tab").forEach((x) => x.classList.toggle("on", x === b));
    ["info", "trades", "holders"].forEach((k) => $("tab-" + k).classList.toggle("hidden", k !== b.dataset.tab));
  });
  if ($("aiSend")) $("aiSend").onclick = aiSend;
  if ($("ideaSubmit")) $("ideaSubmit").onclick = submitIdea;
  if ($("ideaCancel")) $("ideaCancel").onclick = () => $("ideaModal").classList.add("hidden");

  // AI 页：头像 + 带信息去发币
  const aiLogoInput = $("aiLogo");
  if (aiLogoInput) {
    $("aiDrop").onclick = () => aiLogoInput.click();
    aiLogoInput.onchange = async () => {
      const f = aiLogoInput.files[0]; if (!f) return;
      if (f.size > 3 * 1024 * 1024) return toast("图片不能超过 3MB", "err");
      const dataUrl = await shrinkImage(f, 256);
      window.__aiLogo = { file: f, dataUrl };
      $("aiLogoPreview").innerHTML = `<img src="${dataUrl}" alt=""/>`;
    };
  }
  if ($("aiCreate")) $("aiCreate").onclick = async () => {
    // AI 直发 V19：AI 已把参数写进创建表单的隐藏字段，这里读出来映射成内核参数
    const map = [["aiName","fName"],["aiSymbol","fSymbol"],["aiDesc","fDesc"],["aiBuy","fBuy"],["aiX","fX"],["aiTg","fTg"],["aiWeb","fWeb"]];
    for (const [from, to] of map) { const el = $(from); const v = el ? el.value.trim() : ""; if (v && $(to)) $(to).value = v; }
    const name = ($("fName").value || "").trim(), symbol = ($("fSymbol").value || "").trim();
    if (!name || !symbol) { $("aiCreateHint").textContent = "先在右侧填名称和符号"; return; }

    $("aiCreate").disabled = true;
    $("aiCreateHint").textContent = "";
    try {
      if (!window.deployV19Token) throw new Error("模块库未加载，请刷新页面");
      const m = readModules();
      const modPct = Math.min(10000, m.buybackBps + m.dividendBps + m.jackpotBps + m.lpBps + m.creatorBps + m.referralBps);
      // 组合以服务端反查为准；若缓存为空，就用需求原文重新解析一次
      let combo = (lastAIBuild && lastAIBuild.key) ? lastAIBuild.key : "bare";
      try {
        if (!lastAIMods.length && lastUserText) {
          const rp = await fetch("/api/ai/parse", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ text: lastUserText }) });
          const jp = await rp.json();
          if (jp && Array.isArray(jp.modules)) { lastAIMods = jp.modules.slice(); try { refreshCharityField(); } catch (e) {} }
          if (jp && jp.build && jp.build.key) lastAIBuild = jp.build;
        }
      } catch {}
      try {
        if (lastAIMods.length) {
          const r = await fetch("/api/ai/combo", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ modules: lastAIMods }) });
          const j = await r.json();
          if (j && j.ok && j.build && j.build.key) combo = j.build.key;
        }
      } catch {}
      if (modPct > 0 && (!combo || combo === "bare")) {
        throw new Error("组合解析失败（识别到机制但没匹配到模块组合），请重新描述需求再试");
      }
      // 有模块但没给比例时，默认 100% 全给模块（例如"持币分红"就是税全分给持有人）
      let moduleBps = modPct;
      if (moduleBps === 0 && combo && combo !== "bare") moduleBps = 10000;
      const meta = JSON.stringify({ img: (window.__aiLogo && window.__aiLogo.dataUrl) || "", desc: ($("fDesc").value || "").trim(), x: ($("fX").value || "").trim(), tg: ($("fTg").value || "").trim(), web: ($("fWeb").value || "").trim() });
      // 测试网 v2：模块列表直接给 id + 参数（注册表模式）
      let v2mods = [];
      if (window.NET && window.NET.chainId === 97 && lastAIMods.length) {
        const paramsOf = (id) => {
          switch (id) {
            case "jackpot": return { n: Number(m.jackpotEvery || 0) };
            case "earlyBird": return { n: Number(M.earlyBirdN || 100) };
            case "luckyBlock": return { n: Number(M.luckyBlockN || 100) };
            case "streak": return { n: Number(M.streakDays || 7) };
            case "priceLadder": return { n: Number(M.priceLadderPct || 10000) };
            case "milestone": return { n: BigInt(m.burnAtQuote || eth.parseEther("1")) };
            case "charity": return { addr: String(($("aiCharity") && $("aiCharity").value.trim()) || account) };
            case "creatorFee": return { addr: account };
            case "buyback": return { threshold: BigInt(m.burnAtQuote || 50000000000000n) };
            case "firstBuyBack": case "graduationEgg": case "inviteContest": case "seasonPoints":
            case "holderShare": case "teamBattle": case "dailyJackpot": case "wheelSpin": return {};
            case "luckyNumber": return { n: Number(M.luckyNumberN || 1000) };
            case "burnParty": return { n: Number(M.burnPartyN || 10) };
            case "timeVault": return { n: Number(M.timeVaultDays || 7) };
            case "taxRebate": return { n: Number(M.taxRebateDays || 30) };
            case "dipBuy": return { n: Number(M.dipBuyPct || 2000) };
            case "peakSignal": return { n: Number(M.peakN || 3) };
            case "blockLotto": return { n: Number(M.blockLottoN || 1) };
            case "luckyHour": return { n: Number(M.luckyHourH || 12) };
            case "milestoneEgg": return { n: BigInt(M.milestoneEggWei || eth.parseEther("1")) };
            case "airdropTool": return { n: Number(M.airdropN || 100) };
            case "chainJackpot": return { n: Number(M.chainN || 3) };
            case "whaleAlert": return { n: BigInt(eth.parseUnits(String(M.whaleBnb || 1), 18)) };
            case "loyalHolder": return { n: Number(M.loyalDays || 7) };
            case "anniversaryEgg": return { n: Number(M.anniversaryDays || 365) };
            case "antiPaperHand": case "belowIssue": case "buyCountShare": case "panicButton":
            case "weekendParty": case "lastBuyerStanding": case "volumeMedal":
            case "activeTrader": case "buySpendShare": case "firstHour": case "newHighRain":
            case "podium": case "gameNight": case "threeStar": case "friday13":
            case "holderTier": case "topNetBuyer": case "secondChance": case "firstAndLast":
            case "spreadLover": case "bigSpender": case "survivor": return {};
            case "pumpSignal": return { n: Number(M.pumpBps || 1000) };
            case "dumpSignal": return { n: Number(M.dumpBps || 1000) };
            case "luckyWeekday": return { n: Number(M.weekdayN || 5) };
            case "hourGlass": return { n: Number(M.glassHours || 6) };
            case "jumpMilestone": return { n: BigInt(M.jumpStepWei || eth.parseEther("1")) };
            case "whaleGuard": return { a: BigInt(eth.parseUnits(String(M.whaleWeiN || 1), 18)), b: BigInt(eth.parseUnits(String(M.smallWeiN || 0.01), 18)) };
            case "roundTripper": case "oddBlock": case "oddEvenPair": case "fullMoon":
            case "halfLoss": case "spreadProfit": case "whaleCap": case "blockTwins":
            case "fourLeaf": case "luckyPair": case "fullHouse": case "threePeaks":
            case "perfectTen": case "doubleRainbow": case "mysteryBox": case "kingOfHill":
            case "referralTree": case "diceDuel": case "topHolderGuard": case "diamondWeight":
            case "consolation": case "fibonacci": case "primeBuy": case "palinDrome":
            case "lotterySuper": case "weekChallenge": case "goldenRatio": case "mirrorTrade":
            case "stairStep": case "luckySeven": case "pentaKill": case "afternoonTea":
            case "pokerHand": case "blockPali": case "sameTail2": case "doubleDragon":
            case "clockStrike": case "eclipse": case "leapYear": case "unlucky13":
            case "payday": case "millennium": case "hexLetter": case "zeroTail":
            case "roundHundred": case "primeBlock": case "hashPair": case "minutePair":
            case "luckyFirst": case "doubleOrNothing": case "fiveStar": case "lastDigitMatch":
            case "century2": case "blockZero": case "oddTail": case "block3":
            case "fiboBlock": case "threeZeros": case "luckStar": case "priceEven":
            case "topSeller": case "hexPair": case "lastTwo": case "firstSell":
            case "midnight": case "christmas": case "monthEnd": case "seasonSpring":
            case "primeAmount": case "powerOfTwo": case "perfectSquare": case "tripleSame":
            case "straightFlush": case "summerCool": case "autumnGold": case "winterSnow":
            case "priceLadder5": case "rainbow7": case "century": case "longWeekend":
            case "gasWar": case "moonBoots": case "tenPercent": case "hexSeven":
            case "milestone200": case "flatLine": case "whisper": case "luckySquare":
            case "blockEven": case "payday15": case "goldenMinute": case "niceNumber":
            case "doubleSix": case "nineTail": case "zeroNine": case "monthStart":
            case "magicNumber3": case "luckyA": case "tripleDigit": case "twoPairs":
            case "primeSum": case "priceFall": case "rainbow2": case "slot777":
            case "royalFlush": case "blackJack": case "baccarat": case "diceSum":
            case "luckyThree7": case "evenSum": case "luckyClock": case "priceGold":
            case "threeConsec": case "roundTrip3": case "blockLast3": case "luckyWeek":
            case "quarter": case "luckyFib": case "priceSqueeze": case "buyBack":
            case "priceThreeTier": case "luckyMinute3": case "hourEven": case "oddBuy":
            case "evenBuy": case "sellOdd": case "minBuy": case "maxBuy":
            case "priceRound": case "buyRound": case "oddEvenHour": case "zeroOne":
            case "priceSeven": case "oddEvenBuyer": case "monthPrime": case "fiveNine":
            case "tripleTwo": case "priceParity": case "fourSeason": case "luckyTime2":
            case "blockEight": case "buyFive": case "evenOddSum": case "priceFive2":
            case "sixSix2": case "threeEight": case "luckyEight": case "weekFive":
            case "priceUp": case "priceDown": case "tripleFlat": case "hexNine":
            case "luckyTwo": case "blockThree": case "midMonth2": case "hourNine":
            case "hexA9": case "priceNine": case "blockSeven": case "monthEight":
            case "doubleNine": case "tripleOne": case "priceSix": case "blockSix":
            case "hexB": case "tripleSix": case "monthSix": case "luckySix":
            case "luckySeven2": case "priceEight": case "hexC": case "tripleEight":
            case "monthTen": case "smoothSixEight": case "tripleThree": case "fiveFive":
            case "nineNine2": case "twelveTwelve": case "hourTen": case "hexD":
            case "hexE": case "oneMeme": case "mlmThree": case "mlmTier":
            case "pairBonus": case "pointBonus": case "talentBonus": case "reinvestLock":
            case "refRank": case "teamGradBonus": return {};
            case "gapBuy": return { n: Number(M.gapBuyN || 5) };
            case "sellStreak": return { n: Number(M.sellStreakN || 5) };
            case "quietHour": return { n: Number(M.quietMin || 10) };
            case "luckyRemainder": return { n: Number(M.remN || 7) };
            case "zodiac": return { n: Number(M.zodiacNo || 0) };
            case "hodl": return { n: Number(M.hodlN || 3) };
            case "doubleMatch": return { a: Number(M.doubleN || 7), b: Number(M.doubleM || 7) };
            case "dateSum": return { n: Number(M.dateSumN || 7) };
            case "anniversary": return { n: Number(M.annivDays || 30) };
            case "gasPrice": return { n: Number(M.gasFace || 5) };
            case "flashSale": return { a: Number(M.flashSec || 60), b: Number(M.flashPct || 1000) };
            case "amountRange2": return { a: BigInt(eth.parseEther("0.01")), b: BigInt(eth.parseEther("0.05")), c: BigInt(eth.parseEther("0.1")), d: BigInt(eth.parseEther("0.5")) };
            case "blockSum": return { n: Number(M.blockSumN || 7) };
            case "priceTail": return { n: Number(M.priceTailFace || 7) };
            case "volumePulse": return { n: BigInt(eth.parseUnits(String(M.pulseTarget || 1), 18)) };
            case "botShield": return { n: Number(M.botGap || 3) };
            case "lottery3D": return { n: Number(M.lot3D || 777) };
            case "snowball": return { n: Number(M.snowN || 4) };
            case "whaleWhisper": return { n: BigInt(eth.parseUnits(String(M.whaleWhisperWei || 0.5), 18)) };
            case "moonPhase4": return { n: Number(M.moonPhaseN || 2) };
            case "vendingMachine": return { a: BigInt(eth.parseEther("0.01")), b: BigInt(eth.parseEther("0.05")), c: BigInt(eth.parseEther("0.1")) };
            case "luckyWallet": return { n: Number(M.walletCode || 0) };
            case "flashCrash": return { n: Number(M.crashBps || 2000) };
            case "zigZag": return { n: Number(M.zigN || 4) };
            case "feeTier": return { a: BigInt(eth.parseUnits(String(M.tierT1 || 0.1), 18)), b: BigInt(eth.parseUnits(String(M.tierT2 || 1), 18)) };
            case "lastMinute": return { n: Number(M.sprintSec || 60) };
            case "snapshotAirdrop": return { n: Number(M.snapN || 50) };
            case "blockSpeed": return { n: Number(M.speedGap || 3) };
            case "medalTier": return { a: BigInt(eth.parseUnits(String(M.medalSilver || 0.1), 18)), b: BigInt(eth.parseUnits(String(M.medalGold || 0.5), 18)) };
            case "roulette": return { n: Number(M.rouletteNo || 5) };
            case "decayDividend": return { n: Number(M.decayDays || 7) };
            case "holidayEgg": return { a: Number(M.holidayMo || 1), b: Number(M.holidayDy || 1) };
            case "communityChest": return { addr: String(M.chestVault || account) };
            case "luckyBuyer": return { n: Number(M.luckyBuyerN || 88) };
            case "hashLuck": return { n: Number(M.hashFace || 7) };
            case "bornWinner": return { n: Number(M.bornFace || 8) };
            case "goldenCross": return { n: Number(M.crossBps || 5000) };
            case "luckyAmount": return { a: BigInt(eth.parseUnits(String(M.rangeLo || 0.01), 18)), b: BigInt(eth.parseUnits(String(M.rangeHi || 0.05), 18)) };
            case "yolo": return { n: Number(M.yoloBps || 500) };
            case "magicNumber": return { n: BigInt(M.magicWei || eth.parseEther("0.088")) };
            case "minuteLuck": return { n: Number(M.minuteN || 30) };
            case "luckyTimestamp": return { n: Number(M.tsFace || 7) };
            case "charityMatch": return { addr: String(($("aiCharity") && $("aiCharity").value.trim()) || account) };
            case "blockJackpot": return { n: Number(M.blockJackN || 100) };
            case "sixtySix": return { n: Number(M.sixSixN || 66) };
            case "reBuyBonus": return { n: Number(M.reBuyN || 2) };
            case "exitBonus": return { n: Number(M.exitBps || 1000) };
            case "greenCandle": case "redCandle": return { n: Number(M.candleN || 3) };
            case "smallBuyerCare": return { a: BigInt(eth.parseUnits(String(M.smallMaxBnb || 0.01), 18)), b: Number(M.smallN || 50) };
            case "comeback": return { n: Number(M.comebackDays || 7) };
            case "dormantEgg": return { n: Number(M.dormantGap || 10) };
            case "luckyDice": return { n: Number(M.luckyDiceFace || 5) };
            case "moonBag": return { n: Number(M.moonBagPct || 10000) };
            case "stakingTicket": return { n: BigInt(Number(M.stakeMinTokens || 1000)) * BigInt(10) ** 18n };
            case "nightOwl": return { a: Number(M.nightStart || 0), b: Number(M.nightEnd || 6) };
            default: return {};
          }
        };
        v2mods = lastAIMods.map((id) => ({ id, params: paramsOf(id) }));
      }
      const token = await window.deployV19Token({
        name, symbol, meta, comboKey: combo, modules: v2mods,
        P: {
          buyTaxBps: m.buyTaxBps, sellTaxBps: m.sellTaxBps, transferTaxBps: m.transferTaxBps,
          decayDays: m.decayDays, progTaxEndBps: m.progTaxEndBps, holdDays: m.holdDiscountDays,
          holdDiscountBps: m.holdDiscountBps, maxTxBps: m.maxTxBps, maxWalletBps: m.maxWalletBps,
          snipeBlocks: m.snipeBlocks, snipeMaxWei: m.snipeMaxWei, referralBps: m.referralBps,
          moduleBps: moduleBps, cliffDays: m.cliffDays, vestDays: m.vestDays, vestBps: 10000,
          whitelistUntil: m.whitelistUntil || 0, gradTarget: m.gradTarget,
          recips: [account || ZERO], shares: [10000],
          moduleShares: [], lpBps: m.lpBps || 0, burnBps: m.burnBps || 0,
          rampDays: m.rampDays || 0, rampStartBps: m.rampStartBps || 0,
          nftGate: m.nftGate || ZERO, burnAtQuote: m.burnAtQuote || 0n, burnAtBps: m.burnAtBps || 0,
        },
        mp: [BigInt(Math.max(0, Number(m.jackpotEvery || 0))), m.burnAtQuote || 0n, m.burnAtQuote || 0n,
             BigInt(String(($("aiCharity") && $("aiCharity").value.trim()) || account).toLowerCase().startsWith("0x") ? String(($("aiCharity") && $("aiCharity").value.trim()) || account) : 0),
             BigInt(Math.max(1, Number((window.__aiModules && window.__aiModules.earlyBird && window.__aiModules.earlyBird.n) || (M.earlyBirdN) || 100))),
             BigInt(Math.max(1, Number((window.__aiModules && window.__aiModules.luckyBlock && window.__aiModules.luckyBlock.n) || (M.luckyBlockN) || 100))),
             BigInt(Math.max(100, Number((window.__aiModules && window.__aiModules.priceLadder && window.__aiModules.priceLadder.pctBps) || (M.priceLadderPct) || 10000))),
             BigInt(Math.max(1, Number((window.__aiModules && window.__aiModules.streak && window.__aiModules.streak.d) || (M.streakDays) || 7)))],
        onStatus: (t) => { $("aiCreateHint").textContent = t; },
      });
      $("aiCreateHint").textContent = "创建成功";
      location.hash = "#/success/" + token;
    } catch (e) {
      $("aiCreateHint").textContent = "失败：" + String(e.shortMessage || e.message).slice(0, 120);
    }
    $("aiCreate").disabled = false;
  };

  // ── Agent ID 发币（黑客松）：生成「币安 AI 可执行指令」，无需连网站发币 ──
  const AGENT_ID_CONTRACT = "0x60b9262456de011f7d15a54cdd8c48baaa8b022f";
  let agentIdCache = null;
  async function hasAgentId(acc) {
    if (!acc || !window.ethereum) return false;
    try {
      if (agentIdCache && agentIdCache.addr === acc.toLowerCase()) return agentIdCache.ok;
      const provider = new ethers.BrowserProvider(window.ethereum);
      const c = new ethers.Contract(AGENT_ID_CONTRACT, ["function balanceOf(address) view returns (uint256)"], provider);
      const b = await c.balanceOf(acc);
      agentIdCache = { addr: acc.toLowerCase(), ok: b > 0n };
      return agentIdCache.ok;
    } catch (e) { return false; }
  }
  async function agentParamsOf(id) {
    const M = window.__aiModules || {};
    const eth = ethers;
    const acc = window.__walletAccount || "";
    switch (id) {
      case "charityMatch": return { addr: String(($("aiCharity") && $("aiCharity").value.trim()) || acc) };
      case "luckyNumber": return { n: Number(M.luckyNumberN || 7) };
      case "luckyDice": return { n: Number(M.luckyDiceFace || 5) };
      case "wheelSpin": case "roulette": return { n: Number(M.rouletteNo || 5) };
      case "luckyBuyer": return { n: Number(M.luckyBuyerN || 88) };
      case "luckyBlock": return { n: Number(M.luckyBlockN || 100) };
      case "earlyBird": return { n: Number(M.earlyBirdN || 100) };
      case "priceLadder": return { a: BigInt(eth.parseUnits(String(M.priceLadderPct || 10000), 1)) };
      case "streak": return { n: Number(M.streakDays || 7) };
      case "decayDividend": return { n: Number(M.decayDays || 7) };
      case "sixSix": case "sixtySix": return { n: Number(M.sixSixN || 66) };
      case "yolo": return { n: Number(M.yoloBps || 500) };
      case "magicNumber": return { n: BigInt(M.magicWei || eth.parseEther("0.088")) };
      case "minuteLuck": return { n: Number(M.minuteN || 30) };
      case "luckyTimestamp": return { n: Number(M.tsFace || 7) };
      case "blockJackpot": return { n: Number(M.blockJackN || 100) };
      case "hashLuck": return { n: Number(M.hashFace || 7) };
      case "bornWinner": return { n: Number(M.bornFace || 8) };
      case "goldenCross": return { n: Number(M.crossBps || 5000) };
      case "luckyAmount": return { a: BigInt(eth.parseUnits(String(M.rangeLo || 0.01), 18)), b: BigInt(eth.parseUnits(String(M.rangeHi || 0.05), 18)) };
      case "comeback": return { n: Number(M.comebackDays || 7) };
      case "dormantEgg": return { n: Number(M.dormantGap || 10) };
      case "moonBag": return { n: Number(M.moonBagPct || 10000) };
      case "stakingTicket": return { n: BigInt(Number(M.stakeMinTokens || 1000)) * BigInt(10) ** 18n };
      case "nightOwl": return { a: Number(M.nightStart || 0), b: Number(M.nightEnd || 6) };
      case "medalTier": return { a: BigInt(eth.parseUnits(String(M.medalSilver || 0.1), 18)), b: BigInt(eth.parseUnits(String(M.medalGold || 0.5), 18)) };
      case "feeTier": return { a: BigInt(eth.parseUnits(String(M.tierT1 || 0.1), 18)), b: BigInt(eth.parseUnits(String(M.tierT2 || 1), 18)) };
      case "lastMinute": return { n: Number(M.sprintSec || 60) };
      case "snapshotAirdrop": return { n: Number(M.snapN || 50) };
      case "blockSpeed": return { n: Number(M.speedGap || 3) };
      case "communityChest": return { addr: String(M.chestVault || acc) };
      case "reBuyBonus": return { n: Number(M.reBuyN || 2) };
      case "exitBonus": return { n: Number(M.exitBps || 1000) };
      case "greenCandle": case "redCandle": return { n: Number(M.candleN || 3) };
      case "smallBuyerCare": return { a: BigInt(eth.parseUnits(String(M.smallMaxBnb || 0.01), 18)), b: Number(M.smallN || 50) };
      default: return {};
    }
  }
  async function resolveAgentAccount() {
    // 优先用左侧输入框填的地址（不连钱包）；其次用已连接钱包
    const typed = ($("agentWalletAddr") && $("agentWalletAddr").value || "").trim();
    if (/^0x[0-9a-fA-F]{40}$/.test(typed)) return typed;
    if (window.ethereum) {
      try {
        const provider = new ethers.BrowserProvider(window.ethereum);
        const signer = await provider.getSigner();
        const acc = await signer.getAddress();
        if (/^0x[0-9a-fA-F]{40}$/.test(acc)) return acc;
      } catch {}
    }
    return "";
  }
  async function showAgentPayload(fromPanel, mode) {
    const hint = fromPanel ? $("aiCreateHint") : $("agentGenHint");
    try {
      const account = await resolveAgentAccount();
      if (!account) {
        hint.textContent = "先填左侧「Agent ID 钱包地址」（不用连钱包，粘贴 0x 地址即可；合约会自动校验 Agent ID）";
        return;
      }
      if (window.ethereum && !(await hasAgentId(account))) {
        // 已连钱包才做本地预检；未连钱包由合约在链上校验
        hint.textContent = "此入口只对持有 Agent ID（名字.ai）的钱包开放：先在币安 App 领取 Agent ID";
        return;
      }
      const name = ($("aiName").value || "").trim(), symbol = ($("aiSymbol").value || "").trim();
      if (!name || !symbol) { hint.textContent = "先在右侧填名称和符号，再生成指令"; return; }
      // 头像（如果有）：先上传到我们服务器，再写进 meta.img
      let cid = window.__agentLogoCID || "";
      if (!cid && window.__aiLogo && window.__aiLogo.file) {
        hint.textContent = "上传头像中…";
        cid = await uploadLogo(window.__aiLogo.file);
        window.__agentLogoCID = cid;
      }
      const imgUrl = !cid ? "" : (/^https?:\/\//.test(cid) ? cid : (cid.startsWith("/") ? cid : "https://ipfs.io/ipfs/" + cid));
      const meta = JSON.stringify({
        img: imgUrl,
        desc: ($("aiDesc").value || "").trim(),
        x: ($("aiX").value || "").trim(),
        tg: ($("aiTg").value || "").trim(),
        web: ($("aiWeb").value || "").trim(),
      });
      const m = readModules();
      const mods = (lastAIMods.length ? lastAIMods : []).map((id) => ({ id, params: agentParamsOf(id) }));
      if (!mods.length) { hint.textContent = "先跟 AI 说好要挂什么模块（至少 1 个，或去简洁模式）"; return; }
      hint.textContent = "正在生成链上指令…";
      const body = {
        user: account, name, symbol, meta,
        tax: {
          buyTaxBps: m.buyTaxBps, sellTaxBps: m.sellTaxBps, transferTaxBps: m.transferTaxBps,
          decayDays: m.decayDays, progTaxEndBps: m.progTaxEndBps, holdDays: m.holdDiscountDays,
          holdDiscountBps: m.holdDiscountBps, maxTxBps: m.maxTxBps, maxWalletBps: m.maxWalletBps,
          snipeBlocks: m.snipeBlocks, snipeMaxWei: m.snipeMaxWei, referralBps: m.referralBps,
          moduleBps: Math.min(10000, m.buybackBps + m.dividendBps + m.jackpotBps + m.lpBps + m.creatorBps + m.referralBps),
          cliffDays: m.cliffDays, vestDays: m.vestDays, vestBps: 10000,
          gradTarget: m.gradTarget, recips: [account], shares: [10000],
          lpBps: m.lpBps || 0, burnBps: m.burnBps || 0, rampDays: m.rampDays || 0, rampStartBps: m.rampStartBps || 0,
          nftGate: m.nftGate || ZERO, burnAtQuote: m.burnAtQuote || 0, burnAtBps: m.burnAtBps || 0,
        },
        modules: mods,
      };
      const win = Number(($("agentWindow") && $("agentWindow").value) || 0);
      if (win > 0) body.agentWindow = Math.min(1440, win);
      const payloadJson = JSON.stringify(body, (k, v) => (typeof v === "bigint" ? v.toString() : v));
      const r = await fetch("/api/ai/launch-payload", { method: "POST", headers: { "content-type": "application/json" }, body: payloadJson });
      const j = await r.json();
      if (!j.ok) { hint.textContent = "失败：" + (j.error || "未知错误"); return; }

      // 直接发模式：用已连接钱包把同一条 calldata 发出去（Agent ID 由合约校验）
      if (mode === "send") {
        if (!window.ethereum) { hint.textContent = "请先安装/连接钱包"; return; }
        const provider = new ethers.BrowserProvider(window.ethereum);
        const sg = await provider.getSigner();
        const acc = (await sg.getAddress()).toLowerCase();
        if (acc !== String(account).toLowerCase()) {
          hint.textContent = "连钱包的地址和上方填写的地址不一致，请改成 " + account;
          return;
        }
        hint.textContent = "请在钱包里确认交易…";
        const tx = await sg.sendTransaction({ to: j.to, data: j.data, value: BigInt(j.value) });
        hint.textContent = "已提交 " + tx.hash + "，等待上链…";
        await tx.wait();
        hint.textContent = "发币成功";
        location.hash = "#/success/" + j.predicted;
        return;
      }

      hint.textContent = "指令已生成（尾号 1111）";
      const winNote = j.agentWindow ? " · 专属窗口 " + j.agentWindow + " 分钟（到期对所有人开放）" : " · 内盘永久仅 Agent ID 钱包可买";
      $("agentPrompt").value = j.cliCommand;
      $("agentMeta").innerHTML = "预期代币地址：<b>" + j.predicted + "</b> · 创建费 0.001 BNB · 模块 " + j.modules + " 个" + winNote +
        "<br/><details style='margin-top:6px'><summary>旧版长指令（54KB calldata，已不再需要）</summary><textarea rows='3' style='width:100%;font-size:10px' readonly>" + j.data + "</textarea></details>";
      $("agentModal").classList.remove("hidden");
    } catch (e) {
      hint.textContent = "失败：" + String(e.shortMessage || e.message).slice(0, 120);
    }
  }
  if ($("aiAgentPayload")) $("aiAgentPayload").onclick = () => showAgentPayload(true);
  if ($("agentSendBtn")) $("agentSendBtn").onclick = async () => {
    await showAgentPayload(false, "send");
  };
  if ($("agentGenBtn")) $("agentGenBtn").onclick = async () => {
    await showAgentPayload(false);
    if (!$("agentModal").classList.contains("hidden")) {
      try { await navigator.clipboard.writeText($("agentPrompt").value); toast("指令已复制，去发给币安 AI", "ok"); }
      catch { $("agentPrompt").select(); try { document.execCommand("copy"); } catch {} }
    }
  };
  if ($("agentClose")) $("agentClose").onclick = () => $("agentModal").classList.add("hidden");
  refreshCharityField();   // 初始：没选慈善模块就隐藏慈善地址输入
  if ($("agentCopy")) $("agentCopy").onclick = async () => {
    try { await navigator.clipboard.writeText($("agentPrompt").value); toast("已复制，去发给币安 AI", "ok"); }
    catch { $("agentPrompt").select(); try { document.execCommand("copy"); toast("已复制", "ok"); } catch { toast("请手动全选复制", "err"); } }
  };

  if ($("aiGoManual")) $("aiGoManual").onclick = () => {
    const map = [["aiName","fName"],["aiSymbol","fSymbol"],["aiDesc","fDesc"],["aiBuy","fBuy"],["aiX","fX"],["aiTg","fTg"],["aiWeb","fWeb"]];
    for (const [from, to] of map) {
      const v = $(from).value.trim();
      if (v && $(to)) $(to).value = v;
    }
    if (taxBps > 0) { try { renderTax(); } catch {} }
    if (window.__aiLogo) {
      window.__logoFile = window.__aiLogo.file;
      $("upPreview").innerHTML = `<img src="${window.__aiLogo.dataUrl}" alt=""/>`;
    }
    location.hash = "#/create/manual";
  };
  // 标记用户手动编辑，AI 之后不再覆盖这些字段
  ["aiName","aiSymbol","aiDesc","aiX","aiTg","aiWeb","aiBuy"].forEach((id) => {
    const el = $(id);
    if (el) el.addEventListener("input", () => { el.dataset.userEdited = "1"; });
  });
  // 模块面板任何改动 → 刷新右侧摘要
  if (!window.msRefreshBound) {
    window.msRefreshBound = true;
    const ids = ["mBuyTax","mSellTax","mDecay","mMaxTx","mMaxWallet","mSnipe","mSnipeMax","mBuyback","mDividend",
      "mJackpot","mJackpotEvery","mVest","mGrad","mBurn","mLp","mCreator","mRef","mCliff",
      "mProgEnd","mBurnAt","mBurnAtPct","mHoldDays","mHoldPct","mTransferTax","mRampDays","mRampStart","mNftGate","mWlHours"];
    ids.forEach((id) => {
      const el = $(id);
      if (el) { el.addEventListener("input", () => renderModSummary()); el.addEventListener("change", () => renderModSummary()); }
    });
    setTimeout(() => { try { renderModSummary(); } catch (e) { console.error(e); } }, 0);
  }

  // 按用户要求：彻底关闭"回车发送"，只保留「发送」按钮
  $("aiInput").addEventListener("keydown", (e) => {
    if (e.key === "Enter") e.preventDefault();
  });

  const drop = $("drop"), file = $("fLogo");
  drop.onclick = () => file.click();
  file.onchange = () => preview(file.files[0]);
  drop.ondragover = (e) => { e.preventDefault(); drop.style.borderColor = "#8b5cf6"; };
  drop.ondragleave = () => { drop.style.borderColor = ""; };
  drop.ondrop = (e) => { e.preventDefault(); preview(e.dataTransfer.files[0]); };

  $("tpSlip").oninput = () => { const v = Number($("tpSlip").value); if (v > 0 && v <= 50) slippage = v; };
  $("tpBuyAmt").oninput = () => estimateBuy();
  $("tpSellAmt").oninput = () => estimateSell();
  $("tpBuyBtn").onclick = buy;
  $("tpSellBtn").onclick = sell;
  document.querySelectorAll("#tpQuick button").forEach((b) => b.onclick = () => fillSell(b.dataset.p));

  if (window.ethereum?.on) {
    window.ethereum.on("accountsChanged", (accs) => {
      if (!accs || !accs.length) {
        // 钱包主动断开了：只清本地状态，不触发强制重新授权
        signer = null; account = ""; setWalletUI();
        $("tpHold").textContent = "未连接钱包";
      } else {
        account = accs[0]; setWalletUI();
      }
    });
  }
  // 语言切换：分段按钮，点击立即生效（不用下拉，避免展开卡顿感）
  refreshComboStat();
  renderManualHint();
  const seg = $("langSeg");
  if (seg) {
    const paint = () => {
      const now = window.getLang ? window.getLang() : "zh-CN";
      seg.querySelectorAll("button").forEach((b) => b.classList.toggle("on", b.dataset.lang === now));
    };
    seg.querySelectorAll("button").forEach((b) => {
      b.onclick = () => {
        if (b.dataset.lang === (window.getLang && window.getLang())) return;
        window.setLang(b.dataset.lang);
        paint();
        try { if (typeof renderQuotes === "function") renderQuotes(); } catch {}
        try { if (typeof renderModSummary === "function") renderModSummary(); } catch {}
        try { renderList(); } catch {}
        try { refreshComboStat(); } catch {}
        try { renderManualHint(); } catch {}
        if (cur && !$("tokenView").classList.contains("hidden")) loadTokenPage(cur);
        if (curProfileAddr && !$("profileView").classList.contains("hidden")) loadProfile(curProfileAddr);
      };
    });
    paint();
    window.__paintLangSeg = paint;
  }
  const si = $("searchInput");
  if (si) {
    let timer = null;
    si.addEventListener("input", () => { clearTimeout(timer); timer = setTimeout(() => renderSearchResults(si.value), 180); });
    si.addEventListener("keydown", (e) => {
      if (e.key === "Enter") {
        const first = $("searchResults").querySelector(".search-item");
        if (first) first.click();
      }
      if (e.key === "Escape") { $("searchResults").classList.add("hidden"); si.blur(); }
    });
    document.addEventListener("click", (e) => { if (!e.target.closest(".search")) $("searchResults").classList.add("hidden"); });
  }
  // 实时刷新：余额 / 成交 / 持仓（每 10 秒，页面不可见时跳过）
  setInterval(async () => {
    if (document.hidden) return;
    if (!cur || $("tokenView").classList.contains("hidden")) return;
    try { await refreshTokenStats(); } catch {}
    try { await loadTradeData(); renderTradesPanel(cur); drawTokenChart(); } catch {}
    try { await refreshHoldings(); } catch {}
  }, 10000);
  document.addEventListener("visibilitychange", () => {
    if (!document.hidden && cur && !$("tokenView").classList.contains("hidden")) {
      refreshHoldings(); loadTradeData().then(() => renderTradesPanel(cur)).catch(() => {});
    }
  });
  addEventListener("resize", () => { if (cur) drawTokenChart(); });
  if (window.ResizeObserver) {
    const ro = new ResizeObserver(() => { if (cur && !$("tokenView").classList.contains("hidden")) drawTokenChart(); });
    const cvs = $("tpChart");
    if (cvs && cvs.parentElement) ro.observe(cvs.parentElement);
  }
  await loadTokens();
  await loadSiteCfg();
  startStream();
  await autoReconnect();
  if (account && curProfileAddr) loadProfile(curProfileAddr);
}

/* ---------- 路由 ---------- */
function show(view){
  if (view !== "aiView") stopWalker();
  // 不再维护写死的页面列表：隐藏所有 <main>，只显示目标页
  // （之前漏了 modularView / successView，导致新页面白屏）
  document.querySelectorAll("main").forEach((el) => {
    el.classList.toggle("hidden", el.id !== view);
  });
}
// 慈善地址：只有选了慈善类模块才显示（否则填了也没用）—— 顶层函数，AI 回复与初始化都会调用
function refreshCharityField() {
  const cw = document.getElementById("aiCharityWrap");
  if (!cw) return;
  cw.style.display = (typeof lastAIMods !== "undefined" && lastAIMods.some((id) => /charity/i.test(id))) ? "" : "none";
}

function route(){
  const h = location.hash || "#/";
  const m = h.match(/^#\/t\/(0x[a-fA-F0-9]{40})/i);
  if (m) { show("tokenView"); window.scrollTo(0, 0); loadTokenPage(m[1]); return; }
  const sc = h.match(/^#\/success\/(0x[a-fA-F0-9]{40})/i);
  if (sc) { show("successView"); window.scrollTo(0, 0); renderSuccess(sc[1]); return; }
  if (h === "#/create/manual") { show("manualView"); window.scrollTo(0, 0); return; }
  // 模块化（实验）入口已隐藏：直接访问也回落到发币选择页
  if (h === "#/create/modular" || h === "#/modular") { location.hash = "#/create"; return; }
  if (h === "#/create/modular") {
    show("modularView"); window.scrollTo(0, 0);
    if (window.renderModularPanel) window.renderModularPanel().then(() => { if (window.preselectFromHash) window.preselectFromHash(); });
    return;
  }
  // AI 发币 / Agent ID 发币 两个入口共用一个页面，按入口显隐不同元素
  function setAgentMode(on) {
    const q = (sel) => document.querySelector(sel);
    const el = (id) => document.getElementById(id);
    const blk = q(".agent-copy-block");          // 左侧「不连钱包生成指令」块 = Agent ID 专属
    if (blk) blk.style.display = on ? "" : "none";
    if (el("aiAgentPayload")) el("aiAgentPayload").style.display = "none"; // 与左侧块重复，两处都隐藏，统一走左侧
    // AI 发币的动作按钮：Agent ID 模式下隐藏（不连钱包发币，不显示连接钱包创建按钮）
    if (el("aiCreate")) el("aiCreate").style.display = on ? "none" : "";
    if (el("aiGoManual")) el("aiGoManual").style.display = on ? "none" : "";
    // Agent ID 模式：链上只有「发币」一步，没有首买 → 隐藏首买输入，避免误解
    if (el("aiBuyWrap")) el("aiBuyWrap").style.display = on ? "none" : "";
    // 慈善地址：只有挂了慈善类模块才显示
    const cw = el("aiCharityWrap");
    if (cw) cw.style.display = lastAIMods.some((id) => /charity/i.test(id)) ? "" : "none";
  }

  if (h === "#/create/ai") {
    // AI 发币已并入 Agent ID 发币（保持 Agent ID 的专属感）
    location.replace("/agent.html");
    return;
  }
  // Agent ID 专用入口：同一页，但直接定位并高亮「不连钱包生成指令」块
  if (h === "#/create/agent" || h === "#/agent") {
    show("aiView"); startWalker(); setAgentMode(true);
    setTimeout(() => {
      const blk = document.querySelector(".agent-copy-block");
      if (blk) {
        blk.scrollIntoView({ behavior: "smooth", block: "center" });
        blk.classList.add("pulse");
        setTimeout(() => blk.classList.remove("pulse"), 2600);
        const inp = document.getElementById("agentWalletAddr");
        if (inp) { inp.focus(); inp.placeholder = "粘贴你的 Agent ID 钱包地址 0x…（不用连钱包）"; }
      }
    }, 60);
    return;
  }
  if (h === "#/create") { show("createView"); window.scrollTo(0, 0); return; }
  const u = h.match(/^#\/u\/(0x[a-fA-F0-9]{40})(?:\/([a-z]+))?/i);
  if (u) { show("profileView"); window.scrollTo(0, 0); if (u[2]) pfTab = u[2]; loadProfile(u[1]); return; }
  show("homeView");
}


/* ---------- WalletConnect 扫码登录 ---------- */
const WC_PROJECT_ID = "2f96cb018c9e8adfd8faf3a3e42de54a";
let wcProvider = null;

function loadScript(src){
  return new Promise((res, rej) => {
    const s = document.createElement("script");
    s.src = src; s.onload = () => res(); s.onerror = () => rej(new Error("加载扫码组件失败"));
    document.head.appendChild(s);
  });
}

async function connectWalletConnect(){
  const box = $("walletList");
  const status = (txt) => { if (box) box.innerHTML = `<div class="wallet-item" style="cursor:default">${esc(txt)}</div>`; };
  status("正在加载扫码组件…");
  try {
    const hasWC = window.EthereumProvider || window["@walletconnect/ethereum-provider"];
    if (!hasWC) {
      toast("正在加载扫码组件…", "ok");
      // WalletConnect 的浏览器包引用了 Node 的 process，需要补一个空壳
      window.process = window.process || { env: {}, browser: true, version: "", versions: {}, nextTick: (f) => setTimeout(f, 0) };
      window.global = window;
      await loadScript("/wc.js");
    }
    const EP = window.EthereumProvider || (window["@walletconnect/ethereum-provider"] || {}).EthereumProvider;
    if (!EP) throw new Error("扫码组件加载失败，请刷新重试");
    status("正在连接 WalletConnect 中继…");
    const initPromise = EP.init({
      projectId: WC_PROJECT_ID,
      chains: [56],
      showQrModal: true,
      metadata: {
        name: "1meme.meme",
        description: "BSC 一键发币 · 曲线交易",
        url: "https://1meme.meme",
        icons: ["https://1meme.meme/favicon.ico"],
      },
    });
    const timeout = new Promise((_, rej) => setTimeout(() => rej(new Error("连接 WalletConnect 中继超时，请检查网络（可能需要梯子），或改用手机钱包内置浏览器打开本站")), 15000));
    wcProvider = await Promise.race([initPromise, timeout]);
    await wcProvider.connect();
    $("walletModal").classList.add("hidden");
    await connect(wcProvider);
  } catch (e) {
    status("扫码连接失败：" + walletError(e));
    toast(walletError(e), "err");
  }
}

/* ---------- 静默自动重连（不触发钱包弹窗） ---------- */
async function tryRestoreOnce(){
  if (account) return true;
  const list = walletCandidates();
  if (!list.length && window.ethereum) list.push({ name: "wallet", provider: window.ethereum });
  for (const w of list) {
    try {
      const accs = await w.provider.request({ method: "eth_accounts" });
      if (accs && accs.length) {
        chosenProvider = w.provider;
        const bp = new eth.BrowserProvider(w.provider);
        signer = await bp.getSigner();
        account = await signer.getAddress();
        setWalletUI();
        factory = new eth.Contract(CFG.factory, FACTORY_ABI, signer);
        return true;
      }
    } catch {}
  }
  return false;
}

async function autoReconnect(){
  // 钱包插件注入有延迟，重试最多约 3 秒
  for (let i = 0; i < 12; i++) {
    if (await tryRestoreOnce()) return true;
    await new Promise((r) => setTimeout(r, 250));
  }
  return false;
}

// 插件晚到也会触发一次恢复
if (window.addEventListener) {
  const retry = () => { if (!account) tryRestoreOnce(); };
  window.addEventListener("eip6963:announceProvider", retry);
  window.addEventListener("ethereum#initialized", retry);
}

/* ---------- 钱包 ---------- */
/* ---------- 多钱包发现（EIP-6963 + 常见注入） ---------- */
let discovered = [];
let chosenProvider = null;
if (window.addEventListener) {
  window.addEventListener("eip6963:announceProvider", (e) => {
    const d = e.detail;
    if (d && d.provider && !discovered.find((x) => x.info.uuid === d.info.uuid)) discovered.push(d);
  });
  try { window.dispatchEvent(new Event("eip6963:requestProvider")); } catch {}
}
function walletCandidates(){
  const out = [], seen = new Set();
  const push = (name, provider, icon) => { if (!provider || seen.has(provider)) return; seen.add(provider); out.push({ name, provider, icon: icon || "" }); };
  for (const d of discovered) push(d.info.name, d.provider, d.info.icon);
  const eth = window.ethereum;
  if (eth) {
    if (Array.isArray(eth.providers) && eth.providers.length > 1) {
      eth.providers.forEach((p) => push(p.isMetaMask ? "MetaMask" : (p.isOkxWallet ? "OKX Wallet" : (p.isBinance ? "币安钱包" : "浏览器钱包")), p));
    } else {
      push(eth.isMetaMask ? "MetaMask" : (eth.isOkxWallet ? "OKX Wallet" : (eth.isBinance ? "币安钱包" : (eth.isTokenPocket ? "TokenPocket" : "浏览器钱包"))), eth);
    }
  }
  push("OKX Wallet", window.okxwallet);
  push("币安钱包", window.binancew3w || window.binanceWallet);
  push("TokenPocket", window.tokenpocket);
  push("Trust Wallet", window.trustwallet);
  return out;
}

function toast(msg, type = "ok"){
  const wrap = $("toastWrap"); if (!wrap) return;
  try {
    if (window.t) {
      const full = window.t(String(msg));
      if (full !== String(msg)) msg = full;
      else if (String(msg).includes("：")) {
        const i = String(msg).indexOf("：");
        msg = window.t(String(msg).slice(0, i)) + "：" + String(msg).slice(i + 1);
      }
    }
  } catch {}
  const el = document.createElement("div");
  el.className = "toast " + type;
  el.textContent = msg;
  wrap.appendChild(el);
  setTimeout(() => { el.style.transition = "opacity .3s"; el.style.opacity = "0"; setTimeout(() => el.remove(), 320); }, 4200);
}

function openWalletPicker(){
  const list = walletCandidates();
  const box = $("walletList");
  box.innerHTML = list.length ? "" : '<div class="wallet-item" style="cursor:default">没有检测到钱包插件，请先安装下面任意一个</div>';
  list.forEach((w) => {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "wallet-item";
    b.innerHTML = `${w.icon ? `<img src="${esc(w.icon)}"/>` : ""}<span>${esc(w.name)}</span><span class="badge">插件</span>`;
    b.onclick = () => { $("walletModal").classList.add("hidden"); connect(w.provider); };
    box.appendChild(b);
  });
  const qr = document.createElement("button");
  qr.type = "button";
  qr.className = "wallet-item";
  qr.innerHTML = '<span>扫码连接（WalletConnect）</span><span class="badge">手机钱包</span>';
  qr.onclick = () => { connectWalletConnect(); };
  box.appendChild(qr);
  $("walletModal").classList.remove("hidden");
  window.applyI18n && window.applyI18n();
}

function walletError(e){
  if (!e) return "未知错误";
  // ethers 会把底层错误包一层，逐层往下挖
  let code = e.code, msg = e.shortMessage || e.message || "";
  const info = e.info || e.error || {};
  if (info.error) { code = info.error.code ?? code; msg = info.error.message || msg; }
  else if (info.message) { code = info.code ?? code; msg = info.message; }
  if (code === 4001) return "你在钱包里取消了连接";
  if (code === -32002 || /already pending|already have|pending/i.test(msg)) return "钱包里还有未处理的请求：请点开钱包图标完成或取消它，然后再点连接";
  if (code === 4902) return "钱包里没有 BNB Smart Chain，请先添加网络";
  if (/coalesce|failed to fetch|network/i.test(msg)) return "钱包没有响应：请确认钱包处于打开状态后重试";
  return msg || "连接失败";
}

function onWalletClick(){
  if (connecting) { toast("正在等待钱包响应：请点开 MetaMask 图标完成或取消上一次请求", "err"); return; }
  if (!account) {
    const list = walletCandidates();
    if (list.length > 1) return openWalletPicker();
    if (list.length === 1) return connect(list[0].provider);
    return openWalletPicker();
  }
  $("walletMenu").classList.toggle("hidden");
}
function setWalletUI(){
  $("connect").textContent = account ? short(account) : (window.t ? window.t("连接钱包") : "连接钱包");
  $("wmAddr").textContent = account || "—";
}
async function connect(provider){
  if (connecting) return;
  const p = provider || chosenProvider || (walletCandidates()[0] || {}).provider;
  if (!p) { toast("没有检测到钱包，请先安装 MetaMask / OKX / 币安钱包", "err"); return openWalletPicker(); }
  chosenProvider = p;
  connecting = true;
  const btn = $("connect");
  const oldText = btn.textContent;
  btn.disabled = true; btn.textContent = window.t ? window.t("等待钱包…") : "等待钱包…";
  // 40 秒还没回调，说明钱包弹窗被关掉了但请求还挂着，恢复按钮
  const watchdog = setTimeout(() => {
    if (!connecting) return;
    connecting = false;
    btn.disabled = false; btn.textContent = oldText;
    toast("钱包没有响应。请点开浏览器右上角的钱包图标，把待处理的请求取消后再试", "err");
  }, 40000);
  try {
    try { await ensureChain(p); } catch (e) { toast(walletError(e), "err"); return; }
    if (forceManualConnect) {
      try { await p.request({ method: "wallet_requestPermissions", params: [{ eth_accounts: {} }] }); } catch {}
      forceManualConnect = false;
    }
    const bp = new eth.BrowserProvider(p);
    let accounts;
    try { accounts = await p.request({ method: "eth_requestAccounts" }); }
    catch (e) { toast(walletError(e), "err"); return; }
    if (!accounts || !accounts.length) { toast("钱包没有返回任何账户", "err"); return; }
    signer = await bp.getSigner(); account = await signer.getAddress();
  setWalletUI();
  toast("连接成功：" + short(account), "ok");
  factory = new eth.Contract(CFG.factory, FACTORY_ABI, signer);
  refreshBalance();
  if (cur && !$("tokenView").classList.contains("hidden")) loadTokenPage(cur);
  if (curProfileAddr && !$("profileView").classList.contains("hidden")) loadProfile(curProfileAddr);
  } finally {
    clearTimeout(watchdog);
    connecting = false;
    btn.disabled = false;
    btn.textContent = account ? short(account) : (window.t ? window.t("连接钱包") : "连接钱包");
  }
}
async function disconnect(){
  // 撤销本站对钱包的读取授权（MetaMask 支持 wallet_revokePermissions）
  try {
    const et = chosenProvider || window.ethereum;
    if (et?.request) await et.request({ method: "wallet_revokePermissions", params: [{ eth_accounts: {} }] }).catch(() => {});
    if (wcProvider) { try { await wcProvider.disconnect(); } catch {} wcProvider = null; }
  } catch (e) { /* 部分钱包不支持，靠 forceManualConnect 兜底 */ }
  forceManualConnect = true;
  signer = null; account = "";
  setWalletUI();
  $("walletMenu").classList.add("hidden");
  if (provider) factory = new eth.Contract(CFG.factory, FACTORY_ABI, provider);
  if (curProfileAddr && !$("profileView").classList.contains("hidden")) loadProfile(curProfileAddr);
  $("tpHold").textContent = "未连接钱包";
  $("tpQuoteBal").textContent = "—";
  $("quoteBal").textContent = "";
}
async function switchWallet(){
  $("walletMenu").classList.add("hidden");
  try {
    const et = chosenProvider || window.ethereum;
    if (et?.request) await et.request({ method: "wallet_requestPermissions", params: [{ eth_accounts: {} }] });
  } catch {}
  signer = null; account = ""; setWalletUI();
  await connect();
}
async function copyAddress(){
  try { await navigator.clipboard.writeText(account); $("wmCopy").textContent = "已复制"; setTimeout(() => $("wmCopy").textContent = "复制地址", 1200); } catch {}
}

async function ensureChain(provider){
  const et = provider || chosenProvider || window.ethereum;
  if (!et) throw new Error("未检测到钱包");
  const NET = window.NET || { chainId: 56, label: "主网" };
  const isTest = NET.chainId === 97;
  const hexId = "0x" + NET.chainId.toString(16);
  const now = parseInt(await et.request({ method: "eth_chainId" }), 16);
  if (now === NET.chainId) return true;
  try {
    await et.request({ method: "wallet_switchEthereumChain", params: [{ chainId: hexId }] });
  } catch (e) {
    if (e.code === 4902) {
      await et.request({ method: "wallet_addEthereumChain", params: [{
        chainId: hexId, chainName: isTest ? "BNB Smart Chain Testnet" : "BNB Smart Chain",
        nativeCurrency: { name: "BNB", symbol: isTest ? "tBNB" : "BNB", decimals: 18 },
        rpcUrls: [(NET.rpcs || [])[0] || "https://bsc-dataseed.bnbchain.org"],
        blockExplorerUrls: [NET.explorer || "https://bscscan.com"]
      }] });
    } else throw new Error("请把钱包切换到 " + NET.label);
  }
  const after = parseInt(await et.request({ method: "eth_chainId" }), 16);
  if (after !== NET.chainId) throw new Error("请把钱包切换到 " + NET.label);
  return true;
}

/* ---------- 前端编码自检（防止参数不匹配这类问题上线） ---------- */
function frontendSelfCheck(){
  // 注意：字段必须与 V5_CFG_TYPE 完全一致，加模块时同步改这里
  const dummy = {
    buyTaxBps:100, sellTaxBps:100, decayDays:0, maxTxBps:0, maxWalletBps:0,
    snipeBlocks:0, snipeMaxWei:0, buybackBps:0, dividendBps:0, jackpotBps:0,
    burnBps:0, lpBps:0, creatorBps:0, referralBps:0, cliffDays:0, lockLpDays:0,
    router: ZERO,
    progTaxEndBps:0, burnAtQuote:0, burnAtBps:0, holdDiscountDays:0, holdDiscountBps:0,
    transferTaxBps:0, rampDays:0, rampStartBps:0, nftGate: ZERO, whitelistUntil: 0n,
    jackpotEvery:0, vestDays:0, gradTarget: 15000000000000000000n,
    recips: [ZERO], shares: [10000],
  };

  // 结构体字段数必须与类型定义一致，否则直接判定失败
  const cfgFields = (V5_CFG_TYPE.match(/\b(uint16|uint32|uint64|uint40|uint256|address|address\[\]|uint16\[\])\b/g) || []).length;
  if (Object.keys(dummy).length !== cfgFields) {
    return { ok: false, error: `自检字段数不匹配：dummy ${Object.keys(dummy).length} vs 类型 ${cfgFields}` };
  }
  const plat = (platformAddr && eth.isAddress(platformAddr)) ? platformAddr : ZERO;
  try {
    // 1) 克隆字节码一致性
    if (CFG.impl && CFG.cloneHash) {
      const localHash = eth.keccak256(eth.solidityPacked(
        ["bytes","bytes","address","bytes"],
        ["0x3d602d80600a3d3981f3", "0x363d3d373d3d3d363d73", CFG.impl, "0x5af43d82803e903d91602b57fd5bf3"]
      ));
      if (String(CFG.cloneHash).toLowerCase() !== localHash.toLowerCase()) throw new Error("克隆字节码与链上不一致");
    }

    // 2) 工厂 createToken 编码（含 tuple）
    const iface = new eth.Interface(FACTORY_ABI);
    const data = iface.encodeFunctionData("createToken", ["T","T","{}", ZERO, 0n, eth.ZeroHash, dummy]);
    if (!data || data.length < 200) throw new Error("createToken 编码结果异常");

    // 3) 解码回来核对字段数
    const back = abiCoder.decode([V5_CFG_TYPE], abiCoder.encode([V5_CFG_TYPE], [dummy]));
    if (!back || back[0] === undefined) throw new Error("tuple 解码失败");

    return { ok: true };
  } catch (e) {
    return { ok: false, error: String(e.shortMessage || e.message).slice(0, 200) };
  }
}

let platformAddr = "0x40F523e785d00ABC29Ce8B2358F8a0E500C0133d";
let taxBps = 0;                 // 0 / 100 / 300 / 500 / 1000
let taxRows = [{ addr: "", pct: 100 }];

function renderTax(){
  const box = $("taxBox"); if (!box) return;
  // 无税：整块隐藏
  const noTax = (readModules().buyTaxBps === 0 && readModules().sellTaxBps === 0);
  const wrapAll = $("taxSection");
  if (wrapAll) wrapAll.style.display = noTax ? "none" : "";
  const modPanel = $("modPanel");
  if (modPanel) modPanel.style.display = noTax ? "none" : "";
  const hiddenHint = $("modHiddenHint");
  if (hiddenHint) hiddenHint.style.display = noTax ? "" : "none";
  if (noTax) return;
  const left = taxLeftPct();
  const over = moduleTaxPct() > 100;
  if ($("taxLeftHint")) {
    $("taxLeftHint").textContent = over
      ? `⚠️ 模块合计 ${moduleTaxPct().toFixed(0)}%，已超过 100%，请先减少模块占比`
      : left <= 0
        ? "模块已分配 100%，没有剩余可分给收款地址（下面不可填）"
        : `模块已分配 ${moduleTaxPct().toFixed(0)}%，剩余 ${left.toFixed(0)}% 可分配给收款地址`;
  }
  const wrap = $("taxRows"); if (!wrap) return;
  wrap.innerHTML = "";
  // 模块分满：整块收款地址区隐藏（避免"已分完"和"还差X%"同时出现）
  const boxEl = $("taxBox");
  if (boxEl) boxEl.style.display = left <= 0 ? "none" : "";
  if (left <= 0) {
    const el1 = $("taxSum"); if (el1) { el1.textContent = "—"; el1.style.color = "#8f8877"; }
    const g1 = $("taxGap"); if (g1) { g1.textContent = "（模块已分完）"; g1.style.color = "#8f8877"; }
    return;
  }
  if (!taxRows.length) {
    wrap.innerHTML = `<p class="hint" style="color:#1c5c37">未添加收款地址 → 剩余 ${left.toFixed(0)}% 自动给持币分红</p>`;
    const el0 = $("taxSum"); if (el0) { el0.textContent = "—"; el0.style.color = "#1c5c37"; }
    const g0 = $("taxGap"); if (g0) { g0.textContent = "（全部进分红）"; g0.style.color = "#1c5c37"; }
    return;
  }
  taxRows.forEach((row, i) => {
    const div = document.createElement("div");
    div.className = "tax-row";
    div.innerHTML = `<input class="tax-addr" placeholder="0x… 钱包地址" value="${esc(row.addr)}"/>
      <input class="tax-pct" type="number" min="0" max="100" step="1" value="${row.pct}"/><span>%</span>
      <button class="tax-del" type="button">×</button>`;
    div.querySelector(".tax-addr").oninput = (e) => { row.addr = e.target.value.trim(); };
    div.querySelector(".tax-pct").oninput = (e) => { row.pct = Number(e.target.value) || 0; updateTaxSum(); };
    div.querySelector(".tax-del").onclick = () => { taxRows.splice(i, 1); renderTax(); };
    wrap.appendChild(div);
  });
  updateTaxSum();
}

function updateTaxSum(){
  const left = taxLeftPct();
  const sum = taxRows.reduce((a, r) => a + (Number(r.pct) || 0), 0);
  const el = $("taxSum");
  const gap = $("taxGap");
  const diff = left - sum;
  if (el) {
    el.textContent = sum.toFixed(0) + "%";
    el.style.color = Math.abs(diff) < 0.01 ? "#1c5c37" : "#a11d1d";
  }
  if (gap) {
    if (Math.abs(diff) < 0.01) gap.textContent = "（已分完 ✅）";
    else if (diff > 0) gap.textContent = `（还差 ${diff.toFixed(0)}%）`;
    else gap.textContent = `（超出 ${(-diff).toFixed(0)}%）`;
    gap.style.color = Math.abs(diff) < 0.01 ? "#1c5c37" : "#a11d1d";
  }
  if ($("taxLeftHint")) {
    $("taxLeftHint").textContent = `模块已分配 ${moduleTaxPct().toFixed(0)}%，剩余 ${left.toFixed(0)}% 可分配给收款地址`;
  }
}

function updateTaxSumOld(){
  const sum = taxRows.reduce((a, r) => a + (Number(r.pct) || 0), 0);
  const el = $("taxSum");
  if (el) {
    el.textContent = sum + "%";
    el.style.color = sum === 100 ? "#0a7d4d" : "#c0243a";
  }
}

function taxArgs(){
  if (!taxRows.length) return { taxBps: 0, rec: [], shares: [] };
  const rec = taxRows.map((r) => r.addr);
  const shares = taxRows.map((r) => Math.round(Number(r.pct) * 100));   // % → bps
  return { taxBps, rec, shares };
}

function preview(f){
  if (!f) return;
  if (f.size > 3*1024*1024) return $("createHint").textContent = window.t("图片不能超过 3MB");
  const img = document.createElement("img");
  img.src = URL.createObjectURL(f);
  $("upPreview").innerHTML = ""; $("upPreview").appendChild(img);
  logoCID = "";
  window.__logoFile = f;
}

let quoteExpand = false;

function renderQuotes(){
  const box = $("quotes"); if (!box) return;
  box.innerHTML = "";
  for (const cat of QUOTE_CATS) {
    const items = QUOTES.filter((q) => q.cat === cat.id);
    if (!items.length) continue;
    const wrap = document.createElement("div");
    wrap.className = "quote-cat";
    wrap.innerHTML = `<div class="qc-name">${esc(L(cat.name, cat.nameEn || cat.name))}</div>`;
    const row = document.createElement("div");
    row.className = "qc-row";
    wrap.appendChild(row);
    box.appendChild(wrap);

    const collapsed = items.length > 7 && !quoteExpand;
    const shown = collapsed ? items.slice(0, 6) : items;
    for (const q of shown) {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "qbtn" + (q === selectedQuote ? " on" : "");
      const sub = q.native ? L("原生 BNB","Native BNB") : (q.name || (q.addr.slice(0,6)+"…"+q.addr.slice(-4)));
      b.innerHTML = `${q.hot ? '<i class="hot">' + L("热门", "Hot") + '</i>' : ""}${esc(q.sym)}<small>${esc(sub)}</small>`;
      b.onclick = () => { selectedQuote = q; renderQuotes(); refreshBalance(); };
      row.appendChild(b);
    }
    if (items.length > 7) {
      const more = document.createElement("button");
      more.type = "button";
      more.className = "quote-more";
      more.textContent = collapsed ? L(`更多 +${items.length - 6}`, `More +${items.length - 6}`) : L("收起", "Less");
      more.onclick = () => { quoteExpand = !quoteExpand; renderQuotes(); };
      row.appendChild(more);
    }
  }
}

async function refreshBalance(){
  if (!provider || !account) return;
  try {
    const bal = selectedQuote.native
      ? await provider.getBalance(account)
      : await new eth.Contract(selectedQuote.addr, ["function balanceOf(address) view returns (uint256)"], provider).balanceOf(account);
    $("quoteBal").textContent = "余额 " + fmt(eth.formatEther(bal), 4) + " " + selectedQuote.sym;
  } catch {}
}

async function uploadLogo(file){
  // 优先存到我们自己的服务器（IPFS 公共网关在大陆经常超时/限流）
  try {
    const dataUrl = await new Promise((res, rej) => {
      const fr = new FileReader();
      fr.onload = () => res(fr.result);
      fr.onerror = rej;
      fr.readAsDataURL(file);
    });
    const r = await fetch("/api/upload", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ dataUrl }),
    });
    const j = await r.json();
    if (j && j.ok && j.url) return j.url;         // 形如 /img/abc.png
  } catch {}

  // 兜底：老方案（flap 的 IPFS 接口）
  try {
    const q = 'mutation Create($file: Upload!, $meta: MetadataInput!){ create(file: $file, meta: $meta) }';
    const ops = { query: q, variables: { file: null, meta: { description: "", twitter: null, telegram: null, website: null, creator: "0x0000000000000000000000000000000000000000" } } };
    const fd = new FormData();
    fd.append("operations", JSON.stringify(ops));
    fd.append("map", JSON.stringify({ "0": ["variables.file"] }));
    fd.append("0", file, file.name || "logo.png");
    const r = await fetch("https://funcs.flap.sh/api/upload", { method: "POST", body: fd });
    const j = await r.json();
    const cid = j?.data?.create || "";
    return cid ? "https://ipfs.io/ipfs/" + cid : "";
  } catch { return ""; }
}

let aiHistory = [];

/* ---------- 智库 ---------- */
let pendingIdea = null;

function openIdeaModal(reason, text){
  pendingIdea = { reason: reason || "", text: text || "" };
  const m = $("ideaModal"); if (!m) return;
  $("ideaText").value = text || "";
  $("ideaContact").value = "";
  $("ideaHint").textContent = "";
  m.classList.remove("hidden");
}

async function submitIdea(){
  if (!pendingIdea) return;
  const contact = $("ideaContact").value.trim();
  if (!contact) return ($("ideaHint").textContent = "请填写联系方式");
  const btn = $("ideaSubmit"); btn.disabled = true;
  $("ideaHint").textContent = "提交中…";
  try {
    const r = await fetch("/api/ideas", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({
        text: $("ideaText").value.trim(),
        summary: $("ideaText").value.trim(),
        reason: pendingIdea.reason,
        contact,
        wallet: account || "",
        history: aiHistory.slice(-40),
      }),
    });
    const j = await r.json();
    if (!j.ok) throw new Error(j.error || "提交失败");
    $("ideaHint").textContent = "✅ 已提交，编号 " + j.id + "。我们会联系你。";
    setTimeout(() => { $("ideaModal").classList.add("hidden"); }, 1800);
    try { mascotCelebrate(); } catch {}
  } catch (e) {
    $("ideaHint").textContent = "失败：" + (e.message || e);
  }
  btn.disabled = false;
}

function looksLikeCA(t){ return /^0x[0-9a-fA-F]{40}$/.test(String(t).trim()); }

function aiCaCard(addr){
  return `<div class="ai-msg bot" style="--ava:url(/mascot-happy.svg)">
    这是一个代币合约地址。要不要我读它的链上参数，帮你拆解它的机制？
    <div style="margin-top:10px;display:flex;gap:8px;flex-wrap:wrap">
      <a class="btn primary small" href="#/t/${addr}">查看 AI 解读 →</a>
    </div>
  </div>`;
}

async function aiSend(){
  const v = $("aiInput").value.trim(); if (!v) return;
  if (looksLikeCA(v)) {
    $("aiInput").value = "";
    chat.insertAdjacentHTML("beforeend", aiCaCard(v));
    chat.scrollTop = chat.scrollHeight;
    return;
  }
  lastUserText = v;
  const chat = $("aiChat");
  chat.insertAdjacentHTML("beforeend", `<div class="ai-msg me">${esc(v)}</div>`);
  aiHistory.push({ role: "user", content: v });
  $("aiInput").value = "";
  const pid = "p" + Date.now();
  chat.insertAdjacentHTML("beforeend", `<div class="ai-msg bot" id="${pid}" style="--ava:url(/mascot-wow.svg)">思考中…</div>`);
  chat.scrollTop = chat.scrollHeight;

  let res = null;
  try {
    const r = await fetch("/api/ai/parse", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({
        text: v,
        history: aiHistory.slice(-40),
        current: window.__aiModules || null,
        form: {
          name: ($("aiName") || {}).value || "",
          symbol: ($("aiSymbol") || {}).value || "",
          desc: ($("aiDesc") || {}).value || "",
          devBuy: ($("aiBuy") || {}).value || "",
          hasLogo: !!window.__aiLogo,
        },
      }),
    });
    if (r.status === 429) { res = { ok: false, error: "rate_limited" }; }
    else res = await r.json();
  } catch {}
  const pending = $(pid); if (pending) pending.remove();

  // 红线拒绝
  if (res && res.ok && res.refused) {
    chat.insertAdjacentHTML("beforeend", `<div class="ai-msg bot refuse" style="--ava:url(/mascot-wow.svg)">${esc(res.reply || "这个需求我不能做。")}</div>`);
    aiHistory.push({ role: "assistant", content: String(res.reply || "") });
    chat.scrollTop = chat.scrollHeight;
    return;
  }

  // 解析成功
  if (res && res.ok && res.data) {
    // 先应用机制配置（不管有没有币名，都要写进摘要）
    let applied = false;
    if (res.mods) {
      const setV = (id, v) => { const el = $(id); if (el && v !== undefined && v !== null) el.value = String(v); };
      if (res.modulesRaw && typeof res.modulesRaw === "object") window.__aiModules = res.modulesRaw;
      if (res.build && res.build.key) lastAIBuild = res.build;
      if (Array.isArray(res.modules)) { lastAIMods = res.modules.slice(); try { refreshCharityField(); } catch (e) { console.warn("[1meme] charity field refresh failed", e); } }
      if (Array.isArray(res.unsupported)) lastUnsupported = res.unsupported.slice();
      if (res.audit) window.__aiAudit = res.audit;
      const M = res.mods || {};
      setV("mBuyTax", (M.buyTaxBps ?? 100) / 100); setV("mSellTax", (M.sellTaxBps ?? 100) / 100);
      setV("mDecay", M.decayDays); setV("mMaxTx", M.maxTxPct);
      setV("mMaxWallet", M.maxWalletPct); setV("mSnipe", M.snipeBlocks);
      setV("mSnipeMax", M.snipeMaxBnb); setV("mBuyback", M.buybackPct);
      setV("mDividend", M.dividendPct); setV("mJackpot", M.jackpotPct);
      setV("mJackpotEvery", M.jackpotEvery); setV("mVest", M.vestDays);
      setV("mGrad", M.gradBnb);
      setV("mBurn", M.burnPct); setV("mLp", M.lpPct);
      setV("mCreator", M.creatorPct); setV("mRef", M.referralPct);
      setV("mCliff", M.cliffDays);   // LP 永久锁死，无对应输入框
      setV("mProgEnd", M.progTaxEndPct); setV("mBurnAt", M.burnAtBnb);
      setV("mBurnAtPct", M.burnAtPct); setV("mHoldDays", M.holdDays);
      setV("mHoldPct", M.holdPct); setV("mTransferTax", M.transferTaxPct);
      setV("mRampDays", M.rampDays); setV("mRampStart", M.rampStartPct);
      setV("mNftGate", M.nftGate || ""); setV("mWlHours", M.whitelistHours);
      if (typeof renderTax === "function") { try { renderTax(); } catch {} }
      if (typeof renderModSummary === "function") { try { renderModSummary(); } catch (e) { console.error(e); } }
      const box = document.querySelector(".mod-box"); if (box) box.open = true;
      applied = !!((res.modules && res.modules.length) || Object.values(M).some((x) => x && x !== 0 && x !== ""));
    }

    const d = res.data;
    const hasToken = (d.name && d.name.trim()) || (d.symbol && d.symbol.trim());

    // 闲聊 / 信息不足：只回话，不填表
    if (!hasToken) {
      const tt = res.needsThinkTank
        ? `<div style="margin-top:10px"><button class="btn primary small" type="button" onclick="openIdeaModal(${JSON.stringify(res.thinkTankReason || "").replace(/&/g, "&amp;").replace(/"/g, "&quot;")}, ${JSON.stringify(v).replace(/&/g, "&amp;").replace(/"/g, "&quot;")})">提交到智库</button></div>`
        : "";
      const appliedTip = applied ? `<div class="ai-applied">✓ 机制已填入右侧摘要</div>` : "";
      const buildTip = res.build && res.build.key
        ? `<div class="ai-applied" style="margin-top:8px">将用 V19 拼装：<b>${res.build.key === "bare" ? "无模块" : res.build.key}</b>` +
          (res.build.dropped && res.build.dropped.length
            ? `<div class="ai-warn" style="margin-top:4px">⚠️ 暂不支持：${res.build.dropped.join("、")}（这些机制不会生效，创建前请确认）</div>`
            : "") + `</div>`
        : "";
      const unsupTip = (res.unsupported && res.unsupported.length)
        ? `<div class="ai-warn" style="margin-top:6px">⚠️ 平台暂不支持：${res.unsupported.join("、")}</div>`
        : "";
      const auditTip = res.audit
        ? `<div class="ai-audit">
            <div class="aa-title">🔍 AI 机制审查</div>
            <div class="aa-tax">实际成本：买 ${res.audit.tax.buyTotal}% / 卖 ${res.audit.tax.sellTotal}%（含平台 1%）</div>
            ${res.audit.checks.map((c) => `<div class="aa-row ${c.ok ? "" : "bad"}">${c.ok ? "✅" : "❌"} ${esc(c.text)}</div>`).join("")}
            ${res.audit.warnings.map((w) => `<div class="aa-row warn">⚠️ ${esc(w)}</div>`).join("")}
          </div>`
        : "";
      chat.insertAdjacentHTML("beforeend", `<div class="ai-msg bot" style="--ava:url(/mascot-happy.svg)">${esc(res.reply || "我在。告诉我币名、符号和一句话简介就行。")}${appliedTip}${buildTip}${unsupTip}${auditTip}${tt}</div>`);
      aiHistory.push({ role: "assistant", content: String(res.reply || "") });
      chat.scrollTop = chat.scrollHeight;
      return;
    }

    // 有币信息：只填空字段，用户填过的一律不动
    const fill = (id, v) => {
      const el = $(id);
      if (!el || v === undefined || v === null || v === "") return;
      if (el.dataset.userEdited === "1") return;      // 用户改过 → 不覆盖
      if (String(el.value).trim() !== "") return;      // 已有内容 → 不覆盖
      el.value = v;
    };
    fill("aiName", d.name); fill("aiSymbol", d.symbol); fill("aiDesc", d.desc);
    fill("aiX", d.x); fill("aiTg", d.tg); fill("aiWeb", d.web);
    fill("aiBuy", d.devBuyBnb);
    if (res.taxBps > 0) {
      taxBps = res.taxBps;
      taxRows = (res.taxSplits || []).map((x) => ({ addr: x.addr || account || "", pct: x.pct }));
      if (!taxRows.length) taxRows = [{ addr: account || "", pct: 100 }];
      try { renderTax(); } catch {}
    }

    const lines = [];
    if (d.name) lines.push(`· 名称：<b>${esc(d.name)}</b>`);
    if (d.symbol) lines.push(`· 符号：<b>${esc(d.symbol)}</b>`);
    if (d.desc) lines.push(`· 描述：${esc(d.desc)}`);
    if (d.devBuyBnb) lines.push(`· 开发者首买：${d.devBuyBnb} BNB`);
    if (res.mods) {
      const mo = res.mods;
      const tag = [];
      if (mo.buyTaxBps || mo.sellTaxBps) tag.push(`买税 ${mo.buyTaxBps/100}% / 卖税 ${mo.sellTaxBps/100}%`);
      if (mo.decayDays) tag.push(`${mo.decayDays} 天降到 0`);
      if (mo.buybackPct) tag.push(`回购销毁 ${mo.buybackPct}%`);
      if (mo.dividendPct) tag.push(`持币分红 ${mo.dividendPct}%`);
      if (mo.jackpotPct) tag.push(`抽奖池 ${mo.jackpotPct}%`);
      if (mo.maxTxPct) tag.push(`单笔上限 ${mo.maxTxPct}%`);
      if (mo.maxWalletPct) tag.push(`钱包上限 ${mo.maxWalletPct}%`);
      if (mo.snipeBlocks) tag.push(`前 ${mo.snipeBlocks} 块限 ${mo.snipeMaxBnb} BNB`);
      if (mo.vestDays) tag.push(`团队锁 ${mo.vestDays} 天`);
      if (mo.gradBnb) tag.push(`毕业线 ${mo.gradBnb} BNB`);
      if (tag.length) lines.push(`· 机制：${tag.join(" · ")}`);
    }
    const missing = [];
    if (!d.name) missing.push("名称");
    if (!d.symbol) missing.push("符号");

    if (res.needsThinkTank) {
      window.__lastIdea = { reason: res.thinkTankReason || "", text: v };
    }
    chat.insertAdjacentHTML("beforeend", `<div class="ai-msg bot" style="--ava:url(/mascot-yay.svg)">${esc(res.reply || "已经帮你填好右边的表单了。")}
${lines.length ? "<br/>" + lines.join("<br/>") : ""}
${missing.length ? `<br/><br/>还差：<b>${missing.join("、")}</b>` : ""}
${d.name && d.symbol ? "<br/><br/>右边确认无误后点「带着这些信息去发币 →」" : ""}
${res.needsThinkTank ? `<br/><br/><button class="btn primary small" type="button" onclick="openIdeaModal(${JSON.stringify(res.thinkTankReason || "").replace(/&/g, "&amp;").replace(/"/g, "&quot;")}, ${JSON.stringify(v).replace(/&/g, "&amp;").replace(/"/g, "&quot;")})">这个玩法没有？提交到智库</button>` : ""}</div>`);
    aiHistory.push({ role: "assistant", content: String(res.reply || "") + (lines.length ? " " + [d.name, d.symbol, d.desc].filter(Boolean).join(" / ") : "") });
    chat.scrollTop = chat.scrollHeight;
    return;
  }

  // 未配置 key / 上游异常 → 本地兜底
  const zh = /[\u4e00-\u9fa5]/.test(v);
  const limited = res && res.error === "rate_limited";
  chat.insertAdjacentHTML("beforeend", `<div class="ai-msg bot" style="--ava:url(/mascot-wink.svg)">${limited
    ? (zh ? "你问得太快啦，休息一下再问（每小时 120 次）。" : "Too many requests — please wait a bit (120/hour).")
    : (zh ? "AI 刚才没接上，再试一次？如果一直这样告诉我。" : "The AI hiccuped. Try again?")}</div>`);
  chat.scrollTop = chat.scrollHeight;
}

const abiCoder = eth.AbiCoder.defaultAbiCoder();
const V5_CFG_TYPE = "tuple(uint16 buyTaxBps,uint16 sellTaxBps,uint16 decayDays,uint16 maxTxBps,uint16 maxWalletBps,uint16 snipeBlocks,uint256 snipeMaxWei,uint16 buybackBps,uint16 dividendBps,uint16 jackpotBps,uint16 burnBps,uint16 lpBps,uint16 creatorBps,uint16 referralBps,uint16 cliffDays,uint16 lockLpDays,address router,uint16 progTaxEndBps,uint256 burnAtQuote,uint16 burnAtBps,uint16 holdDiscountDays,uint16 holdDiscountBps,uint16 transferTaxBps,uint16 rampDays,uint16 rampStartBps,address nftGate,uint64 whitelistUntil,uint32 jackpotEvery,uint16 vestDays,uint256 gradTarget,address[] recips,uint16[] shares)";

function renderModSummary(){
  const box = $("msBody");
  if (!box) return;
  try { renderModSummaryInner(box); }
  catch (e) {
    box.innerHTML = `<div class="ms-row"><span class="ms-k">渲染失败</span><span class="ms-v">${String(e.message).slice(0,60)}</span></div>`;
    console.error("[1meme] renderModSummary", e);
  }
}

function renderModSummaryInner(box){
  const m = readModules();
  const pct = (bps) => (Number(bps) || 0) / 100;
  const pill = (text, val, cls) => `<span class="ms-pill ${cls || ""}">${text}${val !== undefined ? ` <b>${val}</b>` : ""}</span>`;
  const group = (label, pills) => pills.length
    ? `<div class="ms-group"><span class="ms-k">${label}</span><span class="ms-v">${pills.join("")}</span></div>`
    : "";

  // 税率
  const tax = [];
  if (m.buyTaxBps || m.sellTaxBps) {
    tax.push(pill(L("买","Buy"), pct(m.buyTaxBps) + "%", "tax"));
    tax.push(pill(L("卖","Sell"), pct(m.sellTaxBps) + "%", "tax"));
  }
  if (m.decayDays > 0) tax.push(pill(L(`${m.decayDays} 天降到 0`, `→0 in ${m.decayDays}d`), undefined, "tax"));
  if (m.progTaxEndBps > 0) tax.push(pill(L("募满降到","at full:"), pct(m.progTaxEndBps) + "%", "tax"));
  if (m.holdDiscountDays > 0) tax.push(pill(L(`持有 ${m.holdDiscountDays} 天减`, `hold ${m.holdDiscountDays}d −`), pct(m.holdDiscountBps) + "%", "tax"));
  if (m.transferTaxBps > 0) tax.push(pill(L("转账税","Transfer"), pct(m.transferTaxBps) + "%", "tax"));
  if (!tax.length) tax.push(pill(L("无税","No tax"), undefined, "muted"));

  // 分配
  const dist = [];
  if (m.buybackBps) dist.push(pill(L("回购","Buyback"), pct(m.buybackBps) + "%", "dist"));
  if (m.dividendBps) dist.push(pill(L("分红","Dividend"), pct(m.dividendBps) + "%", "dist"));
  if (m.jackpotBps) dist.push(pill(L("抽奖","Jackpot"), pct(m.jackpotBps) + "%" + (m.jackpotEvery > 0 ? L(` · 每 ${m.jackpotEvery} 笔`, ` · every ${m.jackpotEvery} trades`) : ""), "dist"));
  if (m.lpBps) dist.push(pill(L("加池","LP"), pct(m.lpBps) + "%", "dist"));
  if (m.creatorBps) dist.push(pill(L("创作者","Creator"), pct(m.creatorBps) + "%", "dist"));
  if (m.referralBps) dist.push(pill(L("推荐","Referral"), pct(m.referralBps) + "%", "dist"));
  if (m.burnBps) dist.push(pill(L("销毁","Burn"), pct(m.burnBps) + "%", "dist"));
  const splitSum = pct((m.buybackBps||0) + (m.dividendBps||0) + (m.jackpotBps||0) + (m.lpBps||0) + (m.creatorBps||0) + (m.referralBps||0));
  if (splitSum > 100) {
    dist.push(`<span class="ms-pill over">${L("超额","over")} ${(splitSum - 100).toFixed(0)}%</span>`);
  } else if (splitSum < 100) {
    dist.push(`<span class="ms-pill muted">${L("剩余", "rest ")}${(100 - splitSum).toFixed(0)}% → ${L("接收地址","payout")}</span>`);
  }

  // 限制
  const lim = [];
  if (m.maxTxBps) lim.push(pill(L("单笔","Max tx"), pct(m.maxTxBps) + "%", "limit"));
  if (m.maxWalletBps) lim.push(pill(L("钱包","Max wallet"), pct(m.maxWalletBps) + "%", "limit"));
  if (m.snipeBlocks) lim.push(pill(L(`反狙击 ${m.snipeBlocks} 块`, `Anti-snipe ${m.snipeBlocks} blk`), ethers_amt(m.snipeMaxWei) + " BNB", "limit"));
  if (m.rampDays) lim.push(pill(L(`${m.rampDays} 天放开到`, `open over ${m.rampDays}d to `), pct(m.maxTxBps) + "%", "limit"));
  if (m.whitelistUntil && Number(m.whitelistUntil) * 1000 > Date.now()) {
    const h = Math.max(1, Math.round((Number(m.whitelistUntil) * 1000 - Date.now()) / 3600000));
    lim.push(pill(L("白名单","Whitelist"), h + L(" 小时","h"), "limit"));
  }
  if (m.nftGate && m.nftGate !== ZERO) lim.push(pill(L("NFT 门控","NFT gate"), m.nftGate.slice(0, 6) + "…", "limit"));

  // 其他
  const oth = [];
  oth.push(pill(L("毕业线","Grad target"), eth.formatUnits(m.gradTarget, 18) + " BNB"));
  if (m.vestDays > 0) oth.push(pill(L("团队释放","Vesting"), m.vestDays + L(" 天","d")));
  if (m.cliffDays > 0) oth.push(pill(L("悬崖","Cliff"), m.cliffDays + L(" 天","d")));
  oth.push(pill("LP", L("永久锁死","locked forever"), "dist"));
  if (m.burnAtQuote > 0n) oth.push(pill(L("里程碑烧","Milestone burn"), pct(m.burnAtBps) + "%"));

  let html = group(L("税率","Tax"), tax) + group(L("分配","Allocation"), dist) + group(L("限制","Limits"), lim) + group(L("其他","Other"), oth);

  // AI 审核报告（创建页摘要里再展示一遍，最后确认时也看得到）
  const aud = (typeof window !== "undefined") ? window.__aiAudit : null;
  if (aud && aud.checks && aud.checks.length) {
    html += `<div class="ai-audit compact">
      <div class="aa-title">🔍 AI 机制审查</div>
      <div class="aa-tax">实际成本：买 ${aud.tax.buyTotal}% / 卖 ${aud.tax.sellTotal}%（含平台 1%）</div>
      ${aud.checks.map((c) => `<div class="aa-row ${c.ok ? "" : "bad"}">${c.ok ? "✅" : "❌"} ${esc(c.text)}</div>`).join("")}
      ${aud.warnings.map((w) => `<div class="aa-row warn">⚠️ ${esc(w)}</div>`).join("")}
    </div>`;
  }
  box.innerHTML = html;
}

function ethers_amt(wei){
  const n = Number(eth.formatUnits(wei, 18));
  return n >= 1 ? n.toFixed(2).replace(/\.00$/, "") : n.toFixed(3).replace(/0+$/, "").replace(/\.$/, "");
}

/// 模块（回购/分红/抽奖/加池/创作者/推荐）占税的比例（%）
function moduleTaxPct(){
  const m = readModules();
  return ((m.buybackBps + m.dividendBps + m.jackpotBps + m.lpBps + m.creatorBps + m.referralBps) / 100);
}
function taxLeftPct(){ return Math.max(0, 100 - moduleTaxPct()); }

function splitOverflow(){
  const m = readModules();
  const sum = (m.buybackBps + m.dividendBps + m.jackpotBps + m.lpBps + m.creatorBps + m.referralBps) / 100;
  return { sum, over: sum > 100 };
}

function readModules(){
  const val = (id, dflt) => { const el = $(id); return el ? Number(el.value) : dflt; };
  const split = { buyback: val("mBuyback",0), dividend: val("mDividend",0), jackpot: val("mJackpot",0) };
  const restPct = 100 - split.buyback - split.dividend - split.jackpot;
  return {
    buyTaxBps: Math.max(0, Math.min(1000, Math.round(Number(val("mBuyTax",1) || 1) * 100))),
    sellTaxBps: Math.max(0, Math.min(1000, Math.round(Number(val("mSellTax",1) || 1) * 100))),
    decayDays: Math.max(0, Math.min(60, val("mDecay",0))),
    maxTxBps: Math.round(Math.max(0, Math.min(100, val("mMaxTx",0))) * 100),
    maxWalletBps: Math.round(Math.max(0, Math.min(100, val("mMaxWallet",0))) * 100),
    snipeBlocks: Math.max(0, Math.min(200, val("mSnipe",0))),
    snipeMaxWei: eth.parseEther(String(val("mSnipeMax",0.02))),
    buybackBps: Math.round(Math.max(0, Math.min(100, split.buyback)) * 100),
    dividendBps: Math.round(Math.max(0, Math.min(100, split.dividend)) * 100),
    jackpotBps: Math.round(Math.max(0, Math.min(100, split.jackpot)) * 100),
    jackpotEvery: Math.max(0, Math.min(100000, val("mJackpotEvery",0))),
    vestDays: Math.max(0, Math.min(3650, val("mVest",0))),
    gradTarget: eth.parseEther(String(val("mGrad",15))),
    burnBps: Math.round(Math.max(0, Math.min(10, val("mBurn",0))) * 100),
    lpBps: Math.round(Math.max(0, Math.min(100, val("mLp",0))) * 100),
    creatorBps: Math.round(Math.max(0, Math.min(100, val("mCreator",0))) * 100),
    referralBps: Math.round(Math.max(0, Math.min(100, val("mRef",0))) * 100),
    cliffDays: Math.max(0, Math.min(3650, val("mCliff",0))),
    lockLpDays: 0,   // 平台策略：LP 永久锁死
    router: "0x0000000000000000000000000000000000000000",
    progTaxEndBps: Math.round(Math.max(0, Math.min(10, val("mProgEnd",0))) * 100),
    burnAtQuote: eth.parseEther(String(val("mBurnAt",0))),
    burnAtBps: Math.round(Math.max(0, Math.min(50, val("mBurnAtPct",0))) * 100),
    holdDiscountDays: Math.max(0, Math.min(365, val("mHoldDays",0))),
    holdDiscountBps: Math.round(Math.max(0, Math.min(100, val("mHoldPct",0))) * 100),
    transferTaxBps: Math.round(Math.max(0, Math.min(10, val("mTransferTax",0))) * 100),
    rampDays: Math.max(0, Math.min(365, val("mRampDays",0))),
    rampStartBps: Math.round(Math.max(0, Math.min(100, val("mRampStart",0))) * 100),
    nftGate: (function(){ const el = $("mNftGate"); const v = el ? el.value.trim() : ""; return eth.isAddress(v) ? v : ZERO; })(),
    whitelistUntil: (function(){ const el = $("mWlHours"); const h = el ? Number(el.value) || 0 : 0; return BigInt(h > 0 ? Math.floor(Date.now()/1000) + h*3600 : 0); })(),
    restPct,
  };
}
let vanityOk = null;

async function checkVanitySupport(){
  try {
    if (!CFG.impl || !CFG.cloneHash) return false;
    const local = eth.keccak256(eth.solidityPacked(
      ["bytes","bytes","address","bytes"],
      ["0x3d602d80600a3d3981f3", "0x363d3d373d3d3d363d73", CFG.impl, "0x5af43d82803e903d91602b57fd5bf3"]
    ));
    return String(CFG.cloneHash).toLowerCase() === local.toLowerCase();
  } catch { return false; }
}

async function mineSalt(argsArr, onTick){
  // 克隆架构：地址只由 salt + 固定 initcode 决定，参数不参与地址计算
  if (!CFG.deployer || !CFG.cloneHash) return null;
  const start = BigInt(eth.hexlify(eth.randomBytes(4)));
  const began = Date.now();
  for (let i = 0; i < 600000; i++) {
    const salt = eth.toBeHex(start + BigInt(i), 32);
    const addr = eth.getCreate2Address(CFG.deployer, salt, CFG.cloneHash);
    if (addr.toLowerCase().endsWith("1111")) return salt;
    if (i % 3000 === 0) {
      if (onTick) onTick(i);
      await new Promise((r) => setTimeout(r, 0));
      if (Date.now() - began > 20000) return null;
    }
  }
  return null;
}

/// 手动发币（简洁模式）：强制 0 税、0 机制，走 v2.1 引擎
// 创建者首买上限：内核硬约束 5%（CREATOR_CAP = 5000 万枚）。
// 曲线：out = y*net/(x+net)，x=5e18（虚拟底池）、y=8e26（售卖量）→ 买满 5% 需要的 net ≈ 3.333e17
// 再按平台费 1% + 买入税换算成"应付数量"，留 0.5% 余量。
function maxCreatorBuyWei(taxBps) {
  const X = 5n * 10n ** 18n;
  const Y = 800000000n * 10n ** 18n;
  const CAP = 50000000n * 10n ** 18n;
  const net = (CAP * X) / (Y - CAP);                    // 3.3333e17
  const feeBps = 100n, tb = BigInt(Math.max(0, Math.min(1000, Number(taxBps) || 0)));
  const gross = (net * 10000n) / (10000n - feeBps - tb);
  return (gross * 995n) / 1000n;                        // 留 0.5% 余量，避免边界 revert
}

async function createManualV2(){
  const hint = $("createHint") || $("createHint2");
  try {
    if (!window.deployV19Token) { hint.textContent = "发币模块未加载，请刷新页面"; return; }
    const name = ($("fName").value || "").trim(), symbol = ($("fSymbol").value || "").trim();
    if (!name || !symbol) { hint.textContent = "名称和符号必填"; return; }
    if (!signer) { hint.textContent = "请先连接钱包"; return; }
    let cid = logoCID;
    if (!cid && window.__logoFile) { hint.textContent = "上传图片中…"; cid = await uploadLogo(window.__logoFile); logoCID = cid; }
    const imgUrl = !cid ? "" : (/^https?:\/\//.test(cid) ? cid : (cid.startsWith("/") ? cid : "https://ipfs.io/ipfs/" + cid));
    const x = ($("fX").value || "").trim(), tg = ($("fTg").value || "").trim(), web = ($("fWeb").value || "").trim();
    const meta = JSON.stringify({ img: imgUrl, desc: ($("fDesc").value || "").trim(), x, tg, web });

    // 创建者首买（可选）：单位 BNB；内核硬上限 = 5% 供应量（约 0.335 BNB）
    const buyStr = ($("fBuy").value || "").trim();
    let firstBuyWei = 0n;
    if (buyStr) {
      try { firstBuyWei = eth.parseEther(buyStr); } catch { hint.textContent = "创建者首买数量格式不对"; $("createBtn").disabled = false; return; }
      const maxBuy = maxCreatorBuyWei(0);
      const hintEl = $("fBuyHint");
      if (hintEl) hintEl.textContent = "单位 = BNB，不是币的数量。上限约 " + eth.formatEther(maxBuy).slice(0, 6) + "（买满 5% = 5000 万枚），超过会被合约拒绝";
      if (firstBuyWei > maxBuy) {
        hint.textContent = "创建者首买超上限：最多约 " + eth.formatEther(maxBuy).slice(0, 6) + " BNB（= 5% 供应量），请调小";
        $("createBtn").disabled = false;
        return;
      }
    }

    const grad = Number((document.getElementById("mGrad") || {}).value || 15);
    $("createBtn").disabled = true;
    const token = await window.deployV19Token({
      name, symbol, meta,
      modules: [],
      firstBuyWei,
      P: { buyTaxBps: 0, sellTaxBps: 0, transferTaxBps: 0, moduleBps: 0, gradTarget: eth.parseEther(String(grad)),
           recips: [account || ZERO], shares: [10000] },
      onStatus: (t) => { hint.textContent = t; },
    });
    hint.textContent = "创建成功";
    location.hash = "#/success/" + token;
  } catch (e) {
    hint.textContent = "失败：" + String(e.shortMessage || e.message).slice(0, 120);
  }
  if ($("createBtn")) $("createBtn").disabled = false;
}

async function createToken(opts){
  if (window.LAUNCH_LOCKED) throw new Error("网络繁忙，请稍后再试");

  opts = opts || {};
  const hint = $(opts.hintEl || "createHint") || $("createHint");
  const btn = $(opts.btnEl || "createBtn") || $("createBtn");
  const simpleMode = !opts.fromAI;              // 手动页=简洁模式（强制 0 税）
  if (!signer) return (hint.textContent = "请先连接钱包");
  // 关键：始终用当前 signer 重新绑定工厂合约
  // （页面重新初始化/断开重连后，全局 factory 可能退化成只读 provider，
  //   此时发交易会报 "contract runner does not support sending transactions"）
  let fac;
  let minedAddr = "";
  try { fac = new eth.Contract(CFG.factory, FACTORY_ABI, signer); }
  catch (e) { return (hint.textContent = "钱包未就绪，请重新连接钱包"); }
  const name = $("fName").value.trim(), symbol = $("fSymbol").value.trim();
  const desc = $("fDesc").value.trim(), buy = $("fBuy").value.trim();
  const x = $("fX").value.trim(), tg = $("fTg").value.trim(), web = $("fWeb").value.trim();
  if (!name || !symbol) return hint.textContent = "名称和符号必填";
  if (name.length > 32 || symbol.length > 10) return hint.textContent = window.t("名称 ≤32 字，符号 ≤10 字");

  // 税收分配不能超过 100%
  const so = splitOverflow();
  if (so.over) return hint.textContent = `税收分配合计 ${so.sum.toFixed(0)}%，超过 100%，请减少某项`;

  btn.disabled = true;
  try {
    await ensureChain();
    let cid = logoCID;
    if (!cid && window.__logoFile) { hint.textContent = "上传图片中…"; cid = await uploadLogo(window.__logoFile); logoCID = cid; }
    const imgUrl = !cid ? "" : (/^https?:\/\//.test(cid) ? cid : (cid.startsWith("/") ? cid : "https://ipfs.io/ipfs/" + cid));
    const meta = JSON.stringify({ img: imgUrl, desc, x, tg, web });

    let fee = await fac.creationFee();
    let salt = "0x" + "0".repeat(64);
    // 平台统一使用尾号 1111 的地址
    const canVanity = (vanityOk === true) || await checkVanitySupport();
    if (canVanity) {
      btn.disabled = true;
      showBusy();
      const mcfg = readModules();
      const tcfg = taxArgs();
      // 代币构造参数：(name, symbol, meta, creator, platform, quote, cfg)
      const mined = await mineSalt([name, symbol, meta, account || ZERO, platformAddr, selectedQuote.addr, {
        buyTaxBps: mcfg.buyTaxBps, sellTaxBps: mcfg.sellTaxBps, decayDays: mcfg.decayDays,
        maxTxBps: mcfg.maxTxBps, maxWalletBps: mcfg.maxWalletBps,
        snipeBlocks: mcfg.snipeBlocks, snipeMaxWei: mcfg.snipeMaxWei,
        buybackBps: mcfg.buybackBps, dividendBps: mcfg.dividendBps,
        jackpotBps: mcfg.jackpotBps, jackpotEvery: mcfg.jackpotEvery,
        burnBps: mcfg.burnBps, lpBps: mcfg.lpBps, creatorBps: mcfg.creatorBps,
        referralBps: mcfg.referralBps, cliffDays: mcfg.cliffDays,
        lockLpDays: mcfg.lockLpDays, router: mcfg.router,
        progTaxEndBps: mcfg.progTaxEndBps, burnAtQuote: mcfg.burnAtQuote, burnAtBps: mcfg.burnAtBps,
        holdDiscountDays: mcfg.holdDiscountDays, holdDiscountBps: mcfg.holdDiscountBps,
        transferTaxBps: mcfg.transferTaxBps, rampDays: mcfg.rampDays, rampStartBps: mcfg.rampStartBps,
        nftGate: mcfg.nftGate, whitelistUntil: mcfg.whitelistUntil,
        vestDays: mcfg.vestDays, gradTarget: mcfg.gradTarget,
        recips: tcfg.rec.length ? tcfg.rec : [account || ZERO],
        shares: tcfg.rec.length ? tcfg.shares : [10000],
      }]);
      if (!mined) mined = await mineSalt([name, symbol, meta, account || ZERO, platformAddr, selectedQuote.addr, {
        buyTaxBps: simpleMode ? 0 : mcfg.buyTaxBps, sellTaxBps: simpleMode ? 0 : mcfg.sellTaxBps,
        decayDays: mcfg.decayDays, maxTxBps: mcfg.maxTxBps, maxWalletBps: mcfg.maxWalletBps,
        snipeBlocks: mcfg.snipeBlocks, snipeMaxWei: mcfg.snipeMaxWei, buybackBps: mcfg.buybackBps,
        dividendBps: mcfg.dividendBps, jackpotBps: mcfg.jackpotBps, jackpotEvery: mcfg.jackpotEvery,
        burnBps: mcfg.burnBps, lpBps: mcfg.lpBps, creatorBps: mcfg.creatorBps, referralBps: mcfg.referralBps,
        cliffDays: mcfg.cliffDays, lockLpDays: mcfg.lockLpDays, router: mcfg.router,
        progTaxEndBps: mcfg.progTaxEndBps, burnAtQuote: mcfg.burnAtQuote, burnAtBps: mcfg.burnAtBps,
        holdDiscountDays: mcfg.holdDiscountDays, holdDiscountBps: mcfg.holdDiscountBps,
        transferTaxBps: mcfg.transferTaxBps, rampDays: mcfg.rampDays, rampStartBps: mcfg.rampStartBps,
        nftGate: mcfg.nftGate, whitelistUntil: mcfg.whitelistUntil, vestDays: mcfg.vestDays,
        gradTarget: mcfg.gradTarget, recips: [account || ZERO], shares: [10000],
      }]);
      if (mined) {
        salt = mined;
        try {
          const enc = abiCoder.encode(["string","string","string","address","address","address",V5_CFG_TYPE],
            [name, symbol, meta, account || ZERO, platformAddr, selectedQuote.addr, {
              buyTaxBps: simpleMode ? 0 : mcfg.buyTaxBps, sellTaxBps: simpleMode ? 0 : mcfg.sellTaxBps,
              decayDays: mcfg.decayDays, maxTxBps: mcfg.maxTxBps, maxWalletBps: mcfg.maxWalletBps,
              snipeBlocks: mcfg.snipeBlocks, snipeMaxWei: mcfg.snipeMaxWei, buybackBps: mcfg.buybackBps,
              dividendBps: mcfg.dividendBps, jackpotBps: mcfg.jackpotBps, jackpotEvery: mcfg.jackpotEvery,
              burnBps: mcfg.burnBps, lpBps: mcfg.lpBps, creatorBps: mcfg.creatorBps, referralBps: mcfg.referralBps,
              cliffDays: mcfg.cliffDays, lockLpDays: mcfg.lockLpDays, router: mcfg.router,
              progTaxEndBps: mcfg.progTaxEndBps, burnAtQuote: mcfg.burnAtQuote, burnAtBps: mcfg.burnAtBps,
              holdDiscountDays: mcfg.holdDiscountDays, holdDiscountBps: mcfg.holdDiscountBps,
              transferTaxBps: mcfg.transferTaxBps, rampDays: mcfg.rampDays, rampStartBps: mcfg.rampStartBps,
              nftGate: mcfg.nftGate, whitelistUntil: mcfg.whitelistUntil, vestDays: mcfg.vestDays,
              gradTarget: mcfg.gradTarget, recips: [account || ZERO], shares: [10000],
            }]);
      if (!mined) mined = await mineSalt([name, symbol, meta, account || ZERO, platformAddr, selectedQuote.addr, {
        buyTaxBps: simpleMode ? 0 : mcfg.buyTaxBps, sellTaxBps: simpleMode ? 0 : mcfg.sellTaxBps,
        decayDays: mcfg.decayDays, maxTxBps: mcfg.maxTxBps, maxWalletBps: mcfg.maxWalletBps,
        snipeBlocks: mcfg.snipeBlocks, snipeMaxWei: mcfg.snipeMaxWei, buybackBps: mcfg.buybackBps,
        dividendBps: mcfg.dividendBps, jackpotBps: mcfg.jackpotBps, jackpotEvery: mcfg.jackpotEvery,
        burnBps: mcfg.burnBps, lpBps: mcfg.lpBps, creatorBps: mcfg.creatorBps, referralBps: mcfg.referralBps,
        cliffDays: mcfg.cliffDays, lockLpDays: mcfg.lockLpDays, router: mcfg.router,
        progTaxEndBps: mcfg.progTaxEndBps, burnAtQuote: mcfg.burnAtQuote, burnAtBps: mcfg.burnAtBps,
        holdDiscountDays: mcfg.holdDiscountDays, holdDiscountBps: mcfg.holdDiscountBps,
        transferTaxBps: mcfg.transferTaxBps, rampDays: mcfg.rampDays, rampStartBps: mcfg.rampStartBps,
        nftGate: mcfg.nftGate, whitelistUntil: mcfg.whitelistUntil, vestDays: mcfg.vestDays,
        gradTarget: mcfg.gradTarget, recips: [account || ZERO], shares: [10000],
      }]);
          const ih = eth.keccak256(eth.concat([window.TOKEN_CODE, enc]));
          minedAddr = eth.getCreate2Address(CFG.deployer, mined, ih);
        } catch {}
        try { fee = await fac.vanityFee(); } catch {}
        hint.textContent = "";
      } else {
        hint.textContent = "提示：本次未取得尾号 1111 的地址，已按普通地址发行（不影响使用）";
      }
    }

    const buyWei = buy ? eth.parseEther(buy) : 0n;
    {
      const maxBuy = maxCreatorBuyWei(0);
      const hintEl = $("fBuyHint");
      if (hintEl) hintEl.textContent = "单位 = BNB 数量，不是币的数量。上限约 " + eth.formatEther(maxBuy).slice(0, 6) + "（买满 5% = 5000 万枚），超过会被合约拒绝";
      if (buyWei > maxBuy) {
        return (hint.textContent = "创建者首买超上限：最多约 " + eth.formatEther(maxBuy).slice(0, 6) + "（= 5% 供应量），请调小（超出部分不会自动退款，整笔交易会失败）", (btn.disabled = false));
      }
    }

    // 税收参数校验
    // 税收去向：模块 + 收款地址合计 = 100%
    let autoDividendTopUp = 0;
    const modPct = moduleTaxPct();
    const leftPct = Math.max(0, 100 - modPct);
    let recAddrs = [], recShares = [];
    if (modPct > 100) return (hint.textContent = "模块占比合计超过 100%", (btn.disabled = false));
    if (leftPct > 0.005 && taxRows.length === 0) {
      // 没填收款地址：剩余税全部并入持币分红
      autoDividendTopUp = leftPct;
    } else if (leftPct > 0.005) {
      const rows = taxRows.filter((r) => Number(r.pct) > 0 || r.addr);
      const sumAbs = rows.reduce((a, r) => a + (Number(r.pct) || 0), 0);
      if (Math.abs(sumAbs - leftPct) > 0.5) {
        return (hint.textContent = `税收去向合计 ${sumAbs.toFixed(0)}%，应为 100%（模块 ${modPct.toFixed(0)}% + 收款地址 ${leftPct.toFixed(0)}%）`, (btn.disabled = false));
      }
      for (const r of rows) if (!eth.isAddress(r.addr)) return (hint.textContent = "税收收款地址格式不对", (btn.disabled = false));
      // 绝对百分比 → 相对 shares（剩余归一化到 10000）
      let acc = 0;
      rows.forEach((r, i) => {
        recAddrs.push(r.addr);
        if (i === rows.length - 1) recShares.push(10000 - acc);
        else { const s2 = Math.round((Number(r.pct) || 0) / leftPct * 10000); recShares.push(s2); acc += s2; }
      });
    }

    const m = readModules();
    // 未填收款地址：剩余税并入分红（不掉进平台）
    if (typeof autoDividendTopUp === "number" && autoDividendTopUp > 0) {
      m.dividendBps = Math.min(10000, m.dividendBps + Math.round(autoDividendTopUp * 100));
    }
    if (m.buybackBps + m.dividendBps + m.jackpotBps + m.lpBps + m.creatorBps + m.referralBps > 10000) {
      hint.textContent = "回购+分红+抽奖 合计不能超过 100%";
      btn.disabled = false; return;
    }
    const cfg = {
      buyTaxBps: simpleMode ? 0 : m.buyTaxBps,
      sellTaxBps: simpleMode ? 0 : m.sellTaxBps,
      decayDays: simpleMode ? 0 : m.decayDays,
      maxTxBps: m.maxTxBps, maxWalletBps: m.maxWalletBps,
      snipeBlocks: m.snipeBlocks, snipeMaxWei: m.snipeMaxWei,
      buybackBps: m.buybackBps, dividendBps: m.dividendBps,
      jackpotBps: m.jackpotBps, jackpotEvery: m.jackpotEvery,
      burnBps: m.burnBps, lpBps: m.lpBps, creatorBps: m.creatorBps,
      referralBps: m.referralBps, cliffDays: m.cliffDays,
      lockLpDays: m.lockLpDays, router: m.router,
      progTaxEndBps: m.progTaxEndBps, burnAtQuote: m.burnAtQuote, burnAtBps: m.burnAtBps,
      holdDiscountDays: m.holdDiscountDays, holdDiscountBps: m.holdDiscountBps,
      transferTaxBps: m.transferTaxBps, rampDays: m.rampDays, rampStartBps: m.rampStartBps,
      nftGate: m.nftGate, whitelistUntil: m.whitelistUntil,
      vestDays: m.vestDays, gradTarget: m.gradTarget,
      recips: recAddrs.length ? recAddrs : [account || ZERO],
      shares: recShares.length ? recShares : [10000],
    };

    let value = fee;
    let args = [name, symbol, meta, selectedQuote.addr, 0n, salt, cfg];

    if (selectedQuote.native) { value = fee + buyWei; args[4] = buyWei; }
    else if (buyWei > 0n) {
      hint.textContent = "授权底池代币…";
      const t = new eth.Contract(selectedQuote.addr, ["function approve(address,uint256) returns (bool)"], signer);
      const a = await t.approve(CFG.factory, buyWei); await a.wait();
      args[4] = buyWei;
    }

    hint.textContent = window.t("等待钱包确认…");
    showBusy();
    const tx = await fac.createToken(...args, { value });
    hint.textContent = "已提交 " + tx.hash;
    const rc = await tx.wait();

    // 权威取地址：交易确认后直接问工厂"最后一个代币是谁"，不猜事件也不依赖本地预测
    let newAddr = "";
    try {
      const cnt = await fac.tokenCount();
      const arr = await fac.list(cnt - 1n, 1n);
      if (arr && arr[0] && arr[0] !== ZERO) newAddr = arr[0];
    } catch {}
    // 二次校验：地址必须真的有合约代码
    try {
      if (!newAddr || (await provider.getCode(newAddr)) === "0x") {
        if (typeof minedAddr === "string" && minedAddr && (await provider.getCode(minedAddr)) !== "0x") newAddr = minedAddr;
      }
    } catch {}

    hint.innerHTML = `
      <div class="create-success">
        <div class="cs-title">✅ 创建成功</div>
        <div class="cs-row"><span>合约地址</span><code id="newTokenAddr">${newAddr || "—"}</code>
          ${newAddr ? '<button class="mini" id="csCopy" type="button">复制</button>' : ""}</div>
        <div class="cs-actions">
          ${newAddr ? `<a class="btn primary" href="#/t/${newAddr}">进入代币页 →</a>` : ""}
          <a class="btn ghost" href="#/">回首页看列表</a>
        </div>
      </div>`;
    if (newAddr && $("csCopy")) $("csCopy").onclick = async () => {
      try { await navigator.clipboard.writeText(newAddr); $("csCopy").textContent = "已复制"; setTimeout(() => { $("csCopy").textContent = "复制"; }, 1200); } catch {}
    };
    if (newAddr) { location.hash = "#/success/" + newAddr; }
    try { mascotCelebrate(); toast("🎉 发币成功！", "ok"); } catch {}
    $("fName").value = ""; $("fSymbol").value = ""; $("fDesc").value = ""; $("fBuy").value = "";
    $("upPreview").innerHTML = "<span>＋<br/><small>点击或拖入图片</small></span>";
    window.__logoFile = null; logoCID = "";
    await loadTokens();
  } catch (e) { hideBusy(); hint.textContent = "失败：" + (e.shortMessage || e.message); }
  hideBusy();
  btn.disabled = false;
}

/* ---------- 全局加载 ---------- */
function showBusy(){ const b = $("busy"); if (b) b.classList.remove("hidden"); }
function hideBusy(){ const b = $("busy"); if (b) b.classList.add("hidden"); }

/* ---------- 发币成功页 ---------- */
async function renderSuccess(addr){
  if ($("spAddr")) $("spAddr").textContent = addr;
  if ($("spGo")) $("spGo").href = "#/t/" + addr;
  if ($("spCopy")) $("spCopy").onclick = async () => {
    try { await navigator.clipboard.writeText(addr); $("spCopy").textContent = "已复制"; setTimeout(() => { $("spCopy").textContent = "复制"; }, 1200); } catch {}
  };
  try {
    const t = new eth.Contract(addr, TOKEN_ABI, provider);
    const [n, sym] = await Promise.all([t.name(), t.symbol()]);
    if ($("spName")) $("spName").textContent = n || "未命名代币";
    if ($("spSym")) $("spSym").textContent = sym || "";
  } catch {
    if ($("spName")) $("spName").textContent = "未命名代币";
  }
}

/* ---------- 网络切换 ---------- */
function wireNetToggle(){
  const btn = $("netToggle");
  if (!btn) return;
  const NET = window.NET || { chainId: 56, label: "主网" };
  btn.textContent = NET.chainId === 97 ? "测试网" : "主网";
  btn.title = NET.chainId === 97 ? "当前在 BSC 测试网：这里的代币没有价值，点击切回主网" : "当前在 BSC 主网：真实资金，点击切换到测试网（免费练习）";
  btn.classList.toggle("testnet", NET.chainId === 97);
  // 测试网横幅：页面顶部一条醒目提示（避免把真币充到测试网地址）
  try {
    const old = document.getElementById("netBanner");
    if (old) old.remove();
    if (NET.chainId === 97) {
      const bar = document.createElement("div");
      bar.id = "netBanner";
      bar.className = "net-banner";
      bar.innerHTML = '⚠️ 你正在 <b>BSC 测试网</b>：这里的代币和 BNB 都没有价值 &nbsp;<button type="button" id="netBackMain">切回主网 →</button>';
      document.body.prepend(bar);
      const b = document.getElementById("netBackMain");
      if (b) b.onclick = () => { try { localStorage.setItem("1meme-net", "mainnet"); } catch {} location.reload(); };
    }
  } catch {}
  btn.onclick = () => {
    const cur = (window.NET && window.NET.chainId) === 97;
    try { localStorage.setItem("1meme-net", cur ? "mainnet" : "testnet"); } catch {}
    location.reload();
  };
  // 发币入口固定三档：手动（0 税 0 机制）/ AI / Agent ID；不再把手动卡片改成模块化
}

/* ---------- 列表 ---------- */
async function loadTradeData(){
  try {
    const r = await fetch("/data/trades.json?_=" + Date.now(), { cache: "no-store" });
    tradeData = await r.json();
  } catch { tradeData = tradeData || { tokens: {}, trades: {} }; }
}

async function loadTokens(){
  if (!provider) return;
  try {
    // 两个工厂的代币都读（V18 单体 + V19 模块化），合并展示
    const V19_FACTORY = (window.NET && window.NET.v19) || "0x008ACDd9b294f854f4b504755E33221663E0FEC3";
    // v2.1 注册表工厂（主网新入口：手动/AI/Agent ID 发的币都在这里）
    const V2_FACTORY = (window.NET && window.NET.v2) || "";
    // 三个工厂合并去重（测试网它们可能是同一个，避免列表翻倍）
    const facAddrs = [...new Set([V2_FACTORY, V19_FACTORY, CFG.factory].filter(Boolean).map((a) => String(a).toLowerCase()))];
    const facs = facAddrs.map((a) => new eth.Contract(a, ["function tokenCount() view returns (uint256)","function list(uint256,uint256) view returns (address[])"], provider));
    const counts = await Promise.all(facs.map((f2) => f2.tokenCount().then(Number).catch(() => 0)));
    const lists = await Promise.all(facs.map((f2, i) => counts[i] ? f2.list(0, Math.min(counts[i], 60)).catch(() => []) : []));
    const n = counts.reduce((a, b) => a + b, 0);
    const addrs = [...new Set(lists.flat().map((a) => String(a).toLowerCase()))];   // 三个工厂全部合并（v2 最新在前）
    const stT = $("stTokens"); if (stT) stT.textContent = n;
    await loadTradeData();
    tokensCache = [];
    searchIndex = [];
    let grad = 0, raised = 0;
    // 用 Multicall3 一次抓完（字段 × N 币 = 1 次 RPC），失败的币用占位数据
    // 注意：这里不提前过滤隐藏/测试币——搜索需要能覆盖全部代币，过滤只发生在"进列表"那一步
    let visible = addrs.slice();
    const demoHide = !!window.DEMO_HIDE_TOKENS;   // 展示模式：只隐藏列表，搜索仍可用
    if (demoHide) {
      const a0 = $("stTokens"), b0 = $("stGrad"), c0 = $("stBnb");
      if (a0) a0.textContent = "0"; if (b0) b0.textContent = "0"; if (c0) c0.textContent = "0.00";
    }
    // 首页列表被移除时（没有 #grid）只需要 name/symbol 供搜索用，少读 5 个字段，快很多
    const needList = !!$("grid");
    const FIELDS = needList ? LIST_FIELDS : LIST_FIELDS.filter(([fn]) => fn === "name" || fn === "symbol");
    const calls = [];
    for (const addr of visible) {
      for (const [fn] of FIELDS) {
        try { calls.push({ target: addr, allowFailure: true, callData: TOKEN_IFACE.encodeFunctionData(fn) }); }
        catch { calls.push({ target: addr, allowFailure: true, callData: "0x" }); }
      }
    }
    let results = null;
    if (calls.length) {
      try {
        const mc = new eth.Contract(MULTICALL3, MC_ABI, provider);
        results = await mc.aggregate3.staticCall(calls);
      } catch (e) { console.warn("[1meme] multicall 失败，回退逐个读", e); }
    }
    const perToken = {};
    visible.forEach((addr, i) => {
      const row = {};
      LIST_FIELDS.forEach(([fn, , dflt], k) => {
        row[fn] = dflt;
        const idx2 = FIELDS.findIndex((f) => f[0] === fn);
        const r = idx2 >= 0 && results ? results[i * FIELDS.length + idx2] : null;
        if (r && r.success) {
          try { const v = TOKEN_IFACE.decodeFunctionResult(fn, r.returnData); row[fn] = Array.isArray(v) ? v[0] : v; } catch {}
        }
      });
      perToken[addr] = row;
    });
    // 回退路径：multicall 整体失败时，逐个读（并发 3 个），失败也保留占位
    if (!results) {
      const CHUNK2 = 3;
      for (let i = 0; i < visible.length; i += CHUNK2) {
        await Promise.all(visible.slice(i, i + CHUNK2).map(async (addr) => {
          const t = new eth.Contract(addr, TOKEN_ABI, provider);
          const row = perToken[addr];
          for (const [fn] of FIELDS) {
            try { const v = await t[fn](); row[fn] = v; } catch {}
          }
        }));
      }
    }
    for (const addr of visible) {
      const row = perToken[addr] || {};
      let m = {}; try { m = JSON.parse(row.meta || "{}"); } catch {}
      const graduated = !!row.graduated;
      if (graduated) grad++;
      raised += Number(eth.formatEther(row.realQuote || 0n));
      const meta2 = (tradeData?.tokens || {})[addr.toLowerCase()] || {};
      const nm = row.name && row.name !== "?" ? row.name : (addr.slice(0, 6) + "…" + addr.slice(-4));
      const isTestName = /^(selftest|test|测试)/i.test(nm.trim());
      // 搜索索引：所有能读到的代币都进（含测试币/隐藏币），保证搜索框能找到
      searchIndex.push({ addr, name: nm, symbol: row.symbol || "" });
      // 展示过滤：隐藏名单里的地址、或以 test / selftest / 测试 开头的名字，不上列表
      if (isTestName || isHidden(addr) || demoHide) continue;
      tokensCache.push({
        addr, name: nm, symbol: row.symbol || "", meta: m,
        price: row.price || 0n, rq: row.realQuote || 0n, graduated,
        gradTarget: row.gradTarget || 15n * 10n ** 18n,
        nftGate: row.nftGate || "0x0000000000000000000000000000000000000000",
        createdBlock: meta2.createdBlock || 0, vol24: BigInt(meta2.volume24h || "0"),
      });
    }
    const stG = $("stGrad"), stB = $("stBnb");
    if (stG) stG.textContent = grad;
    if (stB) stB.textContent = raised.toFixed(2);
    renderList();
  } catch (e) { console.warn(e); }
}

function tokenCard(tk){
  const { addr, name, symbol, meta, price, rq, graduated, vol24 } = tk;
  const gradBnb = Number(eth.formatEther(tk.gradTarget || 15n * 10n ** 18n));
  const prog = graduated ? 100 : Math.min(100, Number(eth.formatEther(rq)) / gradBnb * 100);
  const imgSrc = safeUrl(meta.img);
  const cid = (String(imgSrc||"").match(/ipfs\.io\/ipfs\/([A-Za-z0-9]+)/) || [])[1];
  const img = imgSrc
    ? `<img src="${imgSrc}" onerror="this.onerror=null;${cid ? `this.src='https://${cid}.ipfs.dweb.link/';this.onerror=()=>{this.replaceWith(Object.assign(document.createElement('span'),{className:'ph',textContent:'◆'}))}` : "this.style.display='none'"};"/>`
    : `<span class="ph">◆</span>`;
  const el = document.createElement("div");
  el.className = "tok";
  el.innerHTML = `<div class="th">${img}<div><h4>${esc(name)}</h4><small>${esc(symbol)}</small></div></div>
    <div class="meta"><span>价格</span><b>${graduated ? "见 Pancake" : dispPrice(Number(eth.formatEther(price)))}</b></div>
    <div class="meta"><span>已募</span><b>${fmt(eth.formatEther(rq))} / ${gradBnb}</b></div>
    <div class="bar"><i style="width:${prog}%"></i></div>
    <div class="meta" style="margin-top:8px"><span>${graduated ? "已毕业" : "曲线上"}</span><b>${prog.toFixed(1)}%</b></div>
    <div class="meta"><span>24h</span><b>${dispMoney(Number(eth.formatEther(vol24)))}</b></div>
    <div class="meta"><span>CA</span><b class="mono" title="${addr}">${short(addr)}</b></div>`;
  el.onclick = () => { location.hash = "#/t/" + addr; };
  return el;
}

function renderList(){
  const grid = $("grid");
  if (!grid) return;   // 首页列表已移除时直接跳过
  grid.innerHTML = "";
  if (!tokensCache.length) { grid.innerHTML = '<p class="hint">代币即将上线</p>'; return; }
  let list = tokensCache.slice();
  if (sortMode === "grad") {
    list = list.filter((t) => t.graduated);
    if (!list.length) { grid.innerHTML = '<p class="hint">还没有毕业的代币（募满毕业线自动毕业）</p>'; return; }
  }
  if (sortMode === "agent") {
    // Agent ID 代币 = 内盘开了 Agent ID 门控（nftGate 非零）
    list = list.filter((t) => String(t.nftGate || "").toLowerCase() !== "0x0000000000000000000000000000000000000000");
    if (!list.length) { grid.innerHTML = '<p class="hint">还没有 Agent ID 专属代币（用 Agent ID 发币入口发出来的币会出现在这里）</p>'; return; }
  }
  list.sort((a, b) => {
    if (sortMode === "hot") return Number(b.vol24 - a.vol24);
    if (sortMode === "cap") return Number(b.price - a.price);
    return (b.createdBlock || 0) - (a.createdBlock || 0);
  });
  list.forEach((tk) => grid.appendChild(tokenCard(tk)));
  window.applyI18n && window.applyI18n();
}


/* ---------- 收藏 / 关注（本地保存） ---------- */
const LS = {
  favs: () => { try { return JSON.parse(localStorage.getItem("1meme.favs") || "[]"); } catch { return []; } },
  setFavs: (a) => localStorage.setItem("1meme.favs", JSON.stringify(a)),
  follows: () => { try { return JSON.parse(localStorage.getItem("1meme.follows") || "[]"); } catch { return []; } },
  setFollows: (a) => localStorage.setItem("1meme.follows", JSON.stringify(a)),
};
function isFav(addr){ return LS.favs().map((x) => x.toLowerCase()).includes(String(addr).toLowerCase()); }
function toggleFav(addr){
  const a = LS.favs(); const i = a.findIndex((x) => x.toLowerCase() === String(addr).toLowerCase());
  if (i >= 0) a.splice(i, 1); else a.push(String(addr).toLowerCase());
  LS.setFavs(a);
  return i < 0;
}
function isFollowed(addr){ return LS.follows().map((x) => x.toLowerCase()).includes(String(addr).toLowerCase()); }
function toggleFollow(addr){
  const a = LS.follows(); const i = a.findIndex((x) => x.toLowerCase() === String(addr).toLowerCase());
  if (i >= 0) a.splice(i, 1); else a.push(String(addr).toLowerCase());
  LS.setFollows(a);
  return i < 0;
}

/* ---------- 关注（服务器 + 签名） ---------- */
let isFollowedCache = false;

async function apiFollow(target, follow) {
  if (!signer || !account) throw new Error("请先连接钱包");
  const ts = Date.now();
  const msg = `1meme.meme follow\naddress:${account.toLowerCase()}\ntarget:${String(target).toLowerCase()}\nfollow:${follow ? 1 : 0}\nts:${ts}`;
  const sig = await signer.signMessage(msg);
  const r = await fetch("/api/follow", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ address: account, target, follow, ts, sig }) });
  const j = await r.json();
  if (!j.ok) throw new Error(j.error === "bad signature" ? "签名无效" : (j.error || "操作失败"));
  return j;
}

/* ---------- 吉祥物 ---------- */
const MASCOT_FACES = ["/mascot-1.svg", "/mascot-happy.svg", "/mascot-wink.svg", "/mascot-wow.svg", "/mascot-yay.svg"];
let mascotTimer = null, mascotFace = 0, botMsgCount = 0;

function startMascot(){
  const img = $("aiMascot");
  if (!img || mascotTimer) return;
  mascotTimer = setInterval(() => {
    if (document.hidden) return;
    mascotFace = (mascotFace + 1) % MASCOT_FACES.length;
    img.src = MASCOT_FACES[mascotFace];
    // 每换 2 次表情，跳一下
    if (mascotFace % 2 === 0) {
      img.classList.remove("hop");
      void img.offsetWidth;
      img.classList.add("hop");
    }
  }, 2400);
}

const WALK_FRAMES = ["/mascot-walk1.svg","/mascot-walk2.svg","/mascot-walk3.svg","/mascot-walk4.svg","/mascot-walk5.svg","/mascot-walk6.svg"];
const CUTE_FACES = ["/mascot-happy.svg", "/mascot-wink.svg", "/mascot-wow.svg", "/mascot-yay.svg", "/mascot-1.svg"];
let walkerState = null;

let walkerMouse = { x: -999, y: -999 };
function bindWalkerMascot(){
  const img = $("walkerImg");
  if (!img || img.__bound) return;
  img.__bound = true;

  window.addEventListener("mousemove", (e) => { walkerMouse = { x: e.clientX, y: e.clientY }; });

  img.addEventListener("click", () => {
    img.classList.remove("spin");
    void img.offsetWidth;
    img.classList.add("spin");
    burstCoins(8, $("walkerInner"));
    setTimeout(() => img.classList.remove("spin"), 950);
  });
}

// 金币/星星粒子
function burstCoins(n, fromEl){
  const layer = $("fxLayer");
  if (!layer || !fromEl) return;
  const r = fromEl.getBoundingClientRect();
  const cx = r.left + r.width / 2, cy = r.top + r.height / 2;
  const glyphs = ["🪙", "✨", "💰", "⭐"];
  for (let i = 0; i < n; i++) {
    const el = document.createElement("span");
    el.className = "coin";
    el.textContent = glyphs[Math.floor(Math.random() * glyphs.length)];
    el.style.left = cx + "px";
    el.style.top = cy + "px";
    el.style.setProperty("--dx", (Math.random() * 160 - 80).toFixed(0) + "px");
    el.style.setProperty("--dy", (-70 - Math.random() * 90).toFixed(0) + "px");
    el.style.setProperty("--rot", (Math.random() * 720 - 360).toFixed(0) + "deg");
    el.style.animationDelay = (Math.random() * 0.15).toFixed(2) + "s";
    layer.appendChild(el);
    setTimeout(() => el.remove(), 1600);
  }
}

// 发币成功庆祝
function mascotCelebrate(){
  const img = $("walkerImg"), inner = $("walkerInner");
  if (!img) return;
  img.src = "/mascot-yay.svg";
  img.classList.remove("hop");
  void img.offsetWidth;
  img.classList.add("hop");
  burstCoins(16, inner || img);
  setTimeout(() => burstCoins(10, inner || img), 320);
  setTimeout(() => burstCoins(8, inner || img), 640);
}

function startWalker(){
  const box = $("mascotWalker"), img = $("walkerImg");
  if (!box || !img) return;
  box.classList.remove("hidden");
  bindWalkerMascot();
  if (walkerState) return;
  walkerState = { x: 80, dir: 1, v: 1.5, fi: 0, t: 0, pause: 0, raf: 0 };

  const step = (now) => {
    const st = walkerState;
    if (!st) return;
    const dt = Math.min(64, now - (st.t || now));
    st.t = now;
    const maxX = window.innerWidth - 96;

    // 眼睛跟随鼠标
    const imgEl = $("walkerImg"), innerEl = $("walkerInner");
    const myx = walkerMouse.x;
    if (imgEl && innerEl && !imgEl.classList.contains("hop") && !imgEl.classList.contains("spin")) {
      const r = innerEl.getBoundingClientRect();
      const cx = r.left + r.width / 2;
      const dx = myx - cx;
      const near = Math.abs(dx) < 320 && walkerMouse.y > window.innerHeight - 420;
      if (near) {
        st.lookTilt = Math.max(-7, Math.min(7, dx / 26));
        if (!st.pausedFace) imgEl.src = dx > 8 ? "/mascot-look-right.svg" : dx < -8 ? "/mascot-look-left.svg" : "/mascot-1.svg";
      } else {
        st.lookTilt = 0;
        st.pausedFace = false;
      }
    }

    if (st.pause > 0) {
      st.pause -= dt;
    } else {
      st.x += st.dir * st.v * (dt / 16.7);
      if (st.x >= maxX) { st.x = maxX; st.dir = -1; }
      if (st.x <= 8) { st.x = 8; st.dir = 1; }
      if (now - (st.lastFrame || 0) > 120) {
        st.fi = (st.fi + 1) % WALK_FRAMES.length;
        img.src = WALK_FRAMES[st.fi];
        st.lastFrame = now;
      }
      st.pausedFace = false;
      if (Math.random() < 0.0022) {
        st.pause = 1400 + Math.random() * 1400;
        img.src = CUTE_FACES[Math.floor(Math.random() * CUTE_FACES.length)];
        st.pausedFace = true;
        img.classList.remove("hop"); void img.offsetWidth; img.classList.add("hop");
      }
    }

    const bob = Math.sin(now / 105) * 3;
    const tilt = (st.lookTilt || 0) + Math.sin(now / 210) * 2.2;
    const inner = $("walkerInner");
    if (inner) inner.style.transform = `translateX(${st.x}px) translateY(${bob}px) rotate(${tilt}deg) scaleX(${st.dir > 0 ? 1 : -1})`;
    st.raf = requestAnimationFrame(step);
  };
  walkerState.raf = requestAnimationFrame(step);
}

function stopWalker(){
  const box = $("mascotWalker");
  if (box) box.classList.add("hidden");
  if (walkerState) { cancelAnimationFrame(walkerState.raf); walkerState = null; }
}

function botFace(){
  // 给新的 AI 消息轮换表情
  const pool = ["/mascot-happy.svg", "/mascot-wink.svg", "/mascot-wow.svg", "/mascot-yay.svg", "/mascot-1.svg"];
  const f = pool[botMsgCount % pool.length];
  botMsgCount++;
  return f;
}

/* ---------- 站点配置（logo / 轮播图） ---------- */
let siteCfg = { banners: [], logo: "" };
let carouselTimer = null, carouselIdx = 0;

async function loadSiteCfg(){
  try {
    const s = await (await fetch("/api/site", { cache: "no-store" })).json();
    siteCfg = s || { banners: [], logo: "" };
    applySiteCfg();
  } catch {}
}

function applySiteCfg(){
  const logoEl = $("brandLogo");
  if (logoEl && siteCfg.logo) logoEl.innerHTML = `<img src="${esc(siteCfg.logo)}" alt=""/>`;

  const wrap = $("carouselWrap"), track = $("carouselTrack"), dots = $("carouselDots");
  if (!wrap) return;
  if (!siteCfg.banners || !siteCfg.banners.length) { wrap.classList.add("hidden"); return; }
  wrap.classList.remove("hidden");
  track.innerHTML = siteCfg.banners.map((b) => `<img src="${esc(b)}" alt=""/>`).join("");
  dots.innerHTML = siteCfg.banners.map((_, i) => `<i data-i="${i}"></i>`).join("");
  dots.querySelectorAll("i").forEach((d) => d.onclick = () => goSlide(Number(d.dataset.i)));
  carouselIdx = 0;
  goSlide(0);
  if (carouselTimer) clearInterval(carouselTimer);
  carouselTimer = setInterval(() => goSlide((carouselIdx + 1) % siteCfg.banners.length), 4500);
}

function goSlide(i){
  carouselIdx = i;
  const track = $("carouselTrack"), dots = $("carouselDots");
  if (!track) return;
  track.style.transform = `translateX(-${i * 100}%)`;
  if (dots) dots.querySelectorAll("i").forEach((d, k) => d.classList.toggle("on", k === i));
}

/* ---------- 实时推送（SSE） ---------- */
let es = null;
function startStream(){
  if (es || !window.EventSource) return;
  try {
    es = new EventSource("/api/stream");
    es.onmessage = async () => {
      if (!cur || $("tokenView").classList.contains("hidden") || document.hidden) return;
      try {
        await refreshTokenStats();
        await loadTradeData();
        renderTradesPanel(cur);
        autoExtendZoom();
        drawTokenChart();
      } catch {}
    };
    es.onerror = () => { /* 浏览器会自动重连 */ };
  } catch {}
}

// 新蜡烛出现时，如果用户没手动缩放，自动跟随最新
let manualZoom = false;
function autoExtendZoom(){
  if (!manualZoom) chartPan = 0;
}

/* ---------- 搜索 ---------- */
let searchBusy = false;
async function renderSearchResults(q){
  const box = $("searchResults");
  const s = q.trim();
  if (!box) return;
  if (!s) { box.classList.add("hidden"); return; }
  const lower = s.toLowerCase();
  const isFullAddr = /^0x[a-fA-F0-9]{40}$/.test(s);

  // 缓存为空（例如列表被移除/首屏没加载）时，先拉一次
  if (!searchIndex.length && !searchBusy && provider) {
    searchBusy = true;
    try { await loadTokens(); } catch {}
    searchBusy = false;
  }

  const out = [];
  if (isFullAddr) {
    const t = searchIndex.find((x) => x.addr.toLowerCase() === lower);
    if (t) {
      out.push({ kind: "代币", label: `${t.symbol} · ${t.name}`, href: "#/t/" + t.addr });
    } else if (provider) {
      // 不在索引里：直接读链上，能读出名字就当成代币
      try {
        const c = new eth.Contract(s, TOKEN_ABI, provider);
        const [nm, sym] = await Promise.all([c.name(), c.symbol()]);
        if (nm) out.push({ kind: "代币", label: `${sym || ""} · ${nm}`, href: "#/t/" + s });
      } catch {}
    }
    out.push({ kind: "地址", label: s, href: "#/u/" + lower });
  } else if (/^0x[0-9a-fA-F]{2,}$/.test(s)) {
    searchIndex.filter((x) => x.addr.toLowerCase().includes(lower)).slice(0, 6)
      .forEach((t) => out.push({ kind: "代币", label: `${t.symbol} · ${t.name}`, href: "#/t/" + t.addr }));
  } else {
    searchIndex.filter((t) => ((t.name || "") + " " + (t.symbol || "")).toLowerCase().includes(lower)).slice(0, 8)
      .forEach((t) => out.push({ kind: "代币", label: `${t.symbol} · ${t.name}`, href: "#/t/" + t.addr }));
    if (/^[a-z0-9_-]{3,}$/i.test(s) && s.length >= 20) out.push({ kind: "地址", label: s, href: "#/u/" + lower });
  }

  if (!out.length) {
    box.innerHTML = '<div class="search-empty">' + esc(window.t ? window.t("没有找到匹配的代币或地址") : "没有找到匹配的代币或地址") + '</div>';
    box.classList.remove("hidden");
    return;
  }
  box.innerHTML = out.map((r) => `<div class="search-item" data-href="${esc(r.href)}"><span class="kind">${esc(r.kind)}</span><span>${esc(r.label)}</span></div>`).join("");
  box.querySelectorAll(".search-item").forEach((el) => {
    el.onclick = () => { location.hash = el.dataset.href; box.classList.add("hidden"); $("searchInput").value = ""; };
  });
  box.classList.remove("hidden");
  window.applyI18n && window.applyI18n();
}

/* ---------- 个人主页 ---------- */
let curProfileAddr = null;

const capOf = (price) => Number(eth.formatEther(price)) * 1_000_000_000;

let pfTab = "created";

async function loadProfile(addr){
  try {
  curProfileAddr = addr.toLowerCase();
  if (!tokensCache.length && provider) await loadTokens();
  const me = account && account.toLowerCase() === curProfileAddr;
  $("pfEditPanel").classList.add("hidden");
  $("pfEditBtn").style.display = me ? "" : "none";
  $("pfFollowBtn").style.display = me ? "none" : "";
  if (!account) $("pfFollowBtn").style.display = "";
  try {
    const fr = await fetch("/api/following/" + (account ? account.toLowerCase() : "0x0000000000000000000000000000000000000000"), { cache: "no-store" });
    const fj = await fr.json();
    isFollowedCache = (fj.following || []).map((x) => x.toLowerCase()).includes(curProfileAddr);
  } catch { isFollowedCache = false; }
  $("pfFollowBtn").textContent = isFollowedCache ? "已关注" : "关注";
  $("pfAddr").textContent = addr;

  let prof = {};
  try { const r = await fetch("/api/profile/" + curProfileAddr, { cache: "no-store" }); prof = await r.json(); } catch {}
  if ($("pfFollowers")) $("pfFollowers").textContent = prof.followers || 0;
  if ($("pfFollowing")) $("pfFollowing").textContent = prof.following || 0;
  $("pfName").textContent = prof.name || short(addr);
  $("pfAvatar").src = prof.avatar || "";
  $("pfAvatar").style.visibility = prof.avatar ? "visible" : "hidden";
  $("pfNameInput").value = prof.name || "";

  const mine = tokensCache.filter((t) => {
    const m = (tradeData?.tokens || {})[t.addr.toLowerCase()] || {};
    return (m.creator || "").toLowerCase() === curProfileAddr;
  });
  $("pfCount").textContent = mine.length;

  let capNow = 0, capAth = 0;
  for (const t of mine) {
    const priceNow = t.graduated ? 0 : Number(eth.formatEther(t.price));
    capNow += priceNow * 1_000_000_000;
    const trades = (tradeData?.trades || {})[t.addr.toLowerCase()] || [];
    let maxPrice = priceNow;
    for (const tr of trades) {
      const p = tr.price ? Number(eth.formatEther(tr.price)) : Number(tr.quote) / Number(tr.tokens);
      if (p > maxPrice) maxPrice = p;
    }
    capAth += maxPrice * 1_000_000_000;
  }
  if ($("pfCap")) $("pfCap").textContent = capNow.toFixed(3) + " BNB";
  if ($("pfAth")) $("pfAth").textContent = capAth.toFixed(3) + " BNB";

  document.querySelectorAll("[data-ptab]").forEach((b) => b.classList.toggle("on", b.dataset.ptab === pfTab));
  renderProfileBody();
  } catch (e) { const el = $("pfAddr"); if (el) el.textContent = "ERR: " + (e && e.message); console.error(e); }
}

async function scanDividends(addr){
  const list = await factory.list(0, 200).catch(() => []);
  const out = [];
  if (!list.length) return out;
  const mc = new eth.Contract(MULTICALL3, MC_ABI, provider);
  const iface = new eth.Interface(["function dividendOf(address) view returns (uint256)","function symbol() view returns (string)","function balanceOf(address) view returns (uint256)"]);
  const calls = [];
  for (const t of list) {
    calls.push({ target: t, callData: iface.encodeFunctionData("dividendOf", [addr]) });
    calls.push({ target: t, callData: iface.encodeFunctionData("symbol", []) });
  }
  let res;
  try { res = await mc.aggregate(calls); } catch { return out; }
  const datas = res[1];
  for (let i = 0; i < list.length; i++) {
    try {
      const d = iface.decodeFunctionResult("dividendOf", datas[i * 2])[0];
      const sym = list[i] && datas[i * 2 + 1] && datas[i * 2 + 1] !== "0x" ? iface.decodeFunctionResult("symbol", datas[i * 2 + 1])[0] : "";
      if (d > 0n) out.push({ addr: list[i], symbol: sym, amount: Number(eth.formatEther(d)) });
    } catch {}
  }
  return out;
}

async function renderDividends(){
  const box = $("pfBody"); if (!box) return;
  if (!account) { box.innerHTML = '<p class="hint">连接钱包后可查看未领取的分红</p>'; return; }
  box.innerHTML = '<p class="hint">正在扫描分红…</p>';
  const items = await scanDividends(account);
  const usd = (bnb) => bnbUsd ? bnb * bnbUsd : 0;
  const visible = items.filter((x) => usd(x.amount) >= 1);
  const hidden = items.filter((x) => usd(x.amount) < 1);

  if (!items.length) { box.innerHTML = '<p class="hint">没有待领取的分红</p>'; return; }

  const row = (x, i) => `<label class="div-row">
    <input type="checkbox" data-addr="${esc(x.addr)}" ${usd(x.amount) >= 1 ? "checked" : ""}/>
    <span class="div-name">${esc(x.symbol || x.addr.slice(0,8))}</span>
    <span class="div-amt">${x.amount.toFixed(6)} BNB</span>
    <span class="div-usd">${bnbUsd ? "$" + usd(x.amount).toFixed(2) : ""}</span>
  </label>`;

  const total = visible.reduce((a, b) => a + b.amount, 0);
  box.innerHTML = `
    <div class="div-head">
      <b>可领取 ${visible.length} 个币</b>
      <span>合计 ${total.toFixed(6)} BNB${bnbUsd ? " ≈ $" + (total * bnbUsd).toFixed(2) : ""}</span>
    </div>
    <div class="div-list">${visible.map(row).join("")}</div>
    ${hidden.length ? `<details class="div-more"><summary>还有 ${hidden.length} 个币的分红低于 $1（领取不划算，已隐藏）</summary>
      <div class="div-list">${hidden.map(row).join("")}</div></details>` : ""}
    <div class="div-foot">
      <button id="divClaim" class="btn primary" type="button">一键领取选中项</button>
      <span class="hint" id="divHint">gas 由你的钱包支付</span>
    </div>`;

  const btn = $("divClaim");
  if (btn) btn.onclick = () => claimDividends();
}

async function claimDividends(){
  if (!signer) return toast("请先连接钱包", "err");
  const picked = [...document.querySelectorAll(".div-row input:checked")].map((el) => el.dataset.addr);
  if (!picked.length) return toast("没有勾选任何币", "err");
  const btn = $("divClaim"), hint = $("divHint");
  btn.disabled = true; hint.textContent = "等待钱包确认…";
  try {
    await ensureChain();
    const iface = new eth.Interface(["function claimDividend()"]);
    const calls = picked.map((a) => ({ target: a, allowFailure: true, callData: iface.encodeFunctionData("claimDividend", []) }));
    const mc = new eth.Contract(MULTICALL3, MC_ABI, signer);
    const tx = await mc.aggregate3(calls);
    hint.textContent = "已提交 " + tx.hash.slice(0, 10) + "…";
    await tx.wait();
    hint.textContent = "✅ 领取完成";
    toast("✅ 分红已领取", "ok");
    setTimeout(renderDividends, 1200);
  } catch (e) {
    hint.textContent = "失败：" + friendlyErr(e);
  }
  btn.disabled = false;
}

function renderProfileBody(){
  if (pfTab === "divs") { renderDividends(); return; }
  const box = $("pfBody");
  box.innerHTML = "";
  const tokByAddr = (a) => tokensCache.find((t) => t.addr.toLowerCase() === String(a).toLowerCase());

  if (pfTab === "created") {
    const mine = tokensCache.filter((t) => ((tradeData?.tokens || {})[t.addr.toLowerCase()] || {}).creator?.toLowerCase() === curProfileAddr);
    if (!mine.length) { box.innerHTML = '<p class="pf-empty">还没有发过币</p>'; return; }
    const g = document.createElement("div"); g.className = "grid";
    mine.forEach((t) => g.appendChild(tokenCard(t))); box.appendChild(g);
  } else if (pfTab === "favs") {
    const list = LS.favs().map(tokByAddr).filter(Boolean);
    if (!list.length) { box.innerHTML = '<p class="pf-empty">还没有收藏，去代币页点「☆ 收藏」</p>'; return; }
    const g = document.createElement("div"); g.className = "grid";
    list.forEach((t) => g.appendChild(tokenCard(t))); box.appendChild(g);
  } else if (pfTab === "follows") {
    box.innerHTML = '<p class="pf-empty">加载中…</p>';
    const mine = account && account.toLowerCase() === curProfileAddr;
    fetch("/api/following/" + curProfileAddr, { cache: "no-store" })
      .then((r) => r.json())
      .then((j) => {
        const list = j.following || [];
        box.innerHTML = "";
        if (!list.length) { box.innerHTML = '<p class="pf-empty">还没有关注任何地址</p>'; return; }
        list.forEach((a) => {
          const row = document.createElement("div"); row.className = "pf-row";
          row.innerHTML = `<a class="mono" href="#/u/${a}">${a}</a>${mine ? '<button class="btn ghost small" type="button">${window.t("取消关注")}</button>' : ""}`;
          const btn = row.querySelector("button");
          if (btn) btn.onclick = async () => { try { await apiFollow(a, false); renderProfileBody(); } catch (e) { toast(e.message, "err"); } };
          box.appendChild(row);
        });
      })
      .catch(() => { box.innerHTML = '<p class="pf-empty">读取失败</p>'; });
  } else {
    // 资产：本平台代币 + BNB
    const bals = (tradeData?.balances || {});
    const lines = [];
    let total = 0;
    for (const t of tokensCache) {
      const bal = (bals[t.addr.toLowerCase()] || {})[curProfileAddr];
      if (!bal) continue;
      const n = Number(eth.formatUnits(bal, 18));
      if (n <= 0) continue;
      const px = Number(eth.formatEther(t.price));
      const val = n * px;
      total += val;
      lines.push(`<div class="asset-line"><span>${esc(t.symbol || "?")} · ${esc(t.name)}</span><span><b>${n.toLocaleString(undefined, { maximumFractionDigits: 2 })}</b> ≈ ${val.toFixed(4)} BNB</span></div>`);
    }
    let bnb = 0;
    if (provider) { provider.getBalance(curProfileAddr).then((v) => { const el = $("pfBnbLine"); if (el) el.innerHTML = `<b>${fmt(eth.formatEther(v), 4)} BNB</b>`; }).catch(() => {}); }
    box.innerHTML = `<div class="asset-line"><span>BNB</span><span id="pfBnbLine">…</span></div>` + (lines.length ? lines.join("") : '<p class="pf-empty">没有持有本平台代币</p>')
      + `<div class="asset-line" style="border-top:2px solid #e2cd72;margin-top:6px"><span>本平台代币合计</span><span><b>${total.toFixed(4)} BNB</b></span></div>`;
  }
  window.applyI18n && window.applyI18n();
}

async function saveProfile(){
  if (!signer || !account) return $("pfEditHint").textContent = "请先连接钱包";
  if (account.toLowerCase() !== curProfileAddr) return $("pfEditHint").textContent = "只能编辑自己的主页";
  const hint = $("pfEditHint");
  hint.textContent = "处理中…";
  try {
    const name = $("pfNameInput").value.trim().slice(0, 24);
    let avatar = $("pfAvatar").src && $("pfAvatar").src.startsWith("data:") ? $("pfAvatar").src : "";
    const file = $("pfAvatarInput").files[0];
    if (file) avatar = await shrinkImage(file, 96);
    const ts = Date.now();
    const msg = `1meme.meme profile\naddress:${account.toLowerCase()}\nts:${ts}`;
    const sig = await signer.signMessage(msg);
    const r = await fetch("/api/profile", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ address: account, name, avatar, ts, sig }),
    });
    const j = await r.json();
    if (!j.ok) throw new Error(j.error || "保存失败");
    hint.textContent = "✅ 已保存";
    await loadProfile(curProfileAddr);
  } catch (e) { hint.textContent = "失败：" + (e.shortMessage || e.message); }
}

function shrinkImage(file, size){
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => {
      const cv = document.createElement("canvas");
      cv.width = size; cv.height = size;
      const g = cv.getContext("2d");
      const s = Math.min(img.width, img.height);
      g.drawImage(img, (img.width - s) / 2, (img.height - s) / 2, s, s, 0, 0, size, size);
      resolve(cv.toDataURL("image/jpeg", 0.82));
    };
    img.src = URL.createObjectURL(file);
  });
}

/* ---------- 代币页 ---------- *//* ---------- 代币页 ---------- */
let curData = { name: "", symbol: "", price: 0n, rq: 0n, sold: 0n, graduated: false, meta: {} };

async function loadTokenPage(addr){
  cur = addr;
  // AI 解读：按钮 + 追问
  if ($("aiReadSend")) $("aiReadSend").onclick = () => {
    const q = $("aiReadQ").value.trim();
    if (q && cur) { explainToken(cur, q); $("aiReadQ").value = ""; }
  };
  if ($("aiReadQ")) $("aiReadQ").addEventListener("keydown", (e) => { if (e.key === "Enter") e.preventDefault(); });

  if ($("aiReadBody")) {
    $("aiReadBody").innerHTML = '<button id="aiReadBtn" class="mini primary" type="button">生成解读</button>';
    const b = $("aiReadBtn");
    if (b) b.onclick = () => explainToken(addr);
  }
  curToken = new eth.Contract(addr, TOKEN_ABI, provider);
  const t = curToken;
  let name = "?", symbol = "", meta = "", price = 0n, rq = 0n, sold = 0n, graduated = false, total = 0n, creator = ZERO, q = ZERO;
  try {
    [name, symbol, meta, price, rq, sold, graduated, total, creator, q] = await Promise.all([
      t.name(), t.symbol(), t.meta(), t.price(), t.realQuote(), t.sold(), t.graduated(), t.totalSupply(), t.creator(), t.quote()
    ]);
  } catch (e) { console.warn(e); }
  let m = {}; try { m = JSON.parse(meta); } catch {}
  let tax = null;
  try {
    // 逐字段容错：V19 模块化内核没有 buybackBps/dividendBps/jackpotBps/jackpotEvery
    const q = async (fn, dflt = 0n) => { try { return await fn(); } catch { return dflt; } };
    const [bt, st, dd, mtx, mw, snipe, bb, dv, jp, je, vd, gt] = await Promise.all([
      q(() => t.buyTaxBps()), q(() => t.sellTaxBps()), q(() => t.decayDays()), q(() => t.maxTxBps()),
      q(() => t.maxWalletBps()), q(() => t.snipeBlocks()), q(() => t.buybackBps()), q(() => t.dividendBps()),
      q(() => t.jackpotBps()), q(() => t.jackpotEvery()), q(() => t.vestDays()), q(() => t.gradTarget(), 15n * 10n ** 18n),
    ]);
    const rec = []; const sh = [];
    try { for (let i = 0; i < 5; i++) { const r = await t.recips(i); rec.push(r); sh.push(Number(await t.shares(i))); } } catch {}
    tax = { buy: Number(bt), sell: Number(st), decay: Number(dd), maxTx: Number(mtx), maxWallet: Number(mw),
            snipe: Number(snipe), bb: Number(bb), dv: Number(dv), jp: Number(jp), je: Number(je),
            vest: Number(vd), grad: gt, rec, sh };
  } catch {}
  curQuote = q;
  curData = { name, symbol, price, rq, sold, graduated, meta: m, tax, creator };
  renderTokenModules(addr);
  renderLiquidate(addr);

  $("tpName").textContent = name;
  $("tpSym").textContent = symbol;
  const PH = "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" rx="14" fill="#FFF3BD"/><text x="32" y="42" font-size="26" text-anchor="middle" fill="#8A7620">◆</text></svg>');
  const rawImg = safeUrl(m.img);
  $("tpImg").src = rawImg || PH;
  if (rawImg) {
    $("tpImg").onerror = () => {
      // ipfs.io 常被墙/超时，按顺序换网关
      const m2 = rawImg.match(/ipfs\.io\/ipfs\/([A-Za-z0-9]+)/);
      if (m2 && !$("tpImg").dataset.fb) {
        $("tpImg").dataset.fb = "1";
        $("tpImg").src = "https://" + m2[1] + ".ipfs.dweb.link/";
      } else {
        $("tpImg").src = PH;
      }
    };
  }
  $("tpImg").classList.toggle("is-ph", !safeUrl(m.img));
  $("tpQuoteSym").textContent = quoteSym(q);
  if ($("tpTaxRate")) {
    if (tax && (tax.buy || tax.sell)) {
      const same = tax.buy === tax.sell;
      $("tpTaxRate").textContent = same ? (tax.buy / 100) + "%" : `${tax.buy / 100}% / ${tax.sell / 100}%`;
      $("tpTaxRate").title = tax.decay ? `买/卖税率，${tax.decay} 天内降到 0` : "买/卖税率（创建时锁定）";
    } else {
      $("tpTaxRate").textContent = "0%";
    }
  }

  const taxBox = $("tpTax");
  if (taxBox) {
    if (tax && (tax.buy || tax.sell)) {
      const who = (addr2) => {
        const L = addr2.toLowerCase();
        if (L === String(creator).toLowerCase()) return "开发者";
        if (L === String(platformAddr).toLowerCase()) return "平台";
        if (L === "0x000000000000000000000000000000000000dead") return "销毁";
        return addr2.slice(0, 6) + "…" + addr2.slice(-4);
      };
      const rows = [];
      rows.push(`<div><b>买税 ${(tax.buy/100)}%</b> · <b>卖税 ${(tax.sell/100)}%</b>${tax.decay ? ` · ${tax.decay} 天内线性降到 0` : ""}</div>`);
      const parts = [];
      if (tax.bb) parts.push(`回购销毁 ${tax.bb/100}%`);
      if (tax.dv) parts.push(`持币分红 ${tax.dv/100}%`);
      if (tax.jp) parts.push(`抽奖池 ${tax.jp/100}%`);
      if (parts.length) rows.push(`<div>税收去向：${parts.join(" · ")}</div>`);
      if (tax.maxTx) rows.push(`单笔上限 ${tax.maxTx/100}% · 钱包上限 ${tax.maxWallet/100}%`);
      if (tax.snipe) rows.push(`反狙击：前 ${tax.snipe} 个区块`);
      if (tax.vest) rows.push(`团队份额 ${tax.vest} 天线性释放`);
      if (tax.grad) rows.push(`毕业线 ${Number(eth.formatEther(tax.grad))} BNB`);
      const recs = (tax.rec || []).map((a, i) => a && a !== ZERO ? `<div class="rec"><span>${esc(who(a))} <span style="color:#8a7620">${esc(a.slice(0,6)+"…"+a.slice(-4))}</span></span><b>${(tax.sh[i]/100)}%</b></div>` : "").join("");
      taxBox.innerHTML = rows.join("") + recs;
      taxBox.style.display = "";
    } else {
      taxBox.style.display = "none";
    }
  }
  $("tpTokSym").textContent = symbol;

  const links = [];
  if (safeUrl(m.x)) links.push(`<a href="${safeUrl(m.x)}" target="_blank" rel="noopener">X</a>`);
  if (safeUrl(m.tg)) links.push(`<a href="${safeUrl(m.tg)}" target="_blank" rel="noopener">TG</a>`);
  if (safeUrl(m.web)) links.push(`<a href="${safeUrl(m.web)}" target="_blank" rel="noopener">Web</a>`);
  $("tpLinks").innerHTML = links.join(" ");

  const gradBnb = Number(eth.formatEther((tax && tax.grad) || 15n * 10n ** 18n));
  const p = graduated ? 100 : Math.min(100, Number(eth.formatEther(rq)) / gradBnb * 100);
  const priceNum = Number(eth.formatEther(price));
  $("tpPrice").textContent = graduated ? "见 Pancake" : dispPrice(priceNum);
  if ($("tpMcap")) $("tpMcap").textContent = graduated ? "—" : dispMoney(priceNum * 1e9);
  $("tpRaised").textContent = fmt(eth.formatEther(rq)) + " / " + gradBnb;
  $("tpProg").textContent = graduated ? "100%" : p.toFixed(2) + "%";
  $("tpState").textContent = graduated ? "已毕业" : "曲线上";

  if ($("tpCa")) $("tpCa").textContent = addr;
  if ($("tpCopyCa")) $("tpCopyCa").onclick = async () => {
    try { await navigator.clipboard.writeText(addr); $("tpCopyCa").textContent = "已复制"; setTimeout(() => { $("tpCopyCa").textContent = "复制"; }, 1200); } catch {}
  };

  // 税收接收地址（recips[0]，份额最大者优先展示）
  let taxRecipText = "—";
  try {
    const r0 = await token.recips(0);
    const s0 = await token.shares(0);
    if (r0 && r0 !== ZERO) {
      taxRecipText = `<span class="mono">${esc(r0)}</span> <span style="color:#8f8877">（${(Number(s0) / 100).toFixed(0)}% 税收）</span>`;
    }
  } catch {}

  const rows = [
    ["合约地址", `<span class="mono">${esc(addr)}</span> <button class="mini" id="copyCa" type="button">复制</button>`],
    ["创建者", `<span class="mono">${esc(creator)}</span>`],
    ["底池币", esc(quoteSym(q))],
    ["总量", Number(eth.formatUnits(total, 18)).toLocaleString()],
    ["已售", Number(eth.formatUnits(sold, 18)).toLocaleString()],
    ["毕业线", gradBnb + " " + esc(quoteSym(q))],
    ["创建时间", fmtTime(((tradeData?.tokens || {})[String(addr).toLowerCase()] || {}).createdAt)],
    ["毕业时间", graduated ? fmtTime(((tradeData?.tokens || {})[String(addr).toLowerCase()] || {}).graduatedAt) : "—"],
    ["平台费", "买卖各 1%"],
    ["LP 状态", `<span style="color:#0f3f24;font-weight:700">永久锁死</span> <span style="color:#8f8877">（毕业时 LP 打进 0xdead，任何人无法撤池）</span>`],
    ["税收接收", taxRecipText],
    ["合约", `<a href="https://bscscan.com/address/${addr}#code" target="_blank" rel="noopener">BscScan 已验证 ↗</a>`],
  ];
  $("tpInfo").innerHTML = rows.map(([k, v]) => `<tr><td>${k}</td><td>${v}</td></tr>`).join("");
  const cp = $("copyCa");
  if (cp) cp.onclick = async () => { try { await navigator.clipboard.writeText(addr); cp.textContent = "已复制"; setTimeout(() => cp.textContent = "复制", 1200); } catch {} };

  drawTokenChart();
  renderTradesPanel(addr);

  // 毕业后：收起曲线买卖框，给出去 Pancake 的醒目入口
  document.querySelectorAll("#tokenView .trade-block, #tokenView .slip").forEach((el) => {
    el.style.display = graduated ? "none" : "";
  });
  $("tpBuyBtn").disabled = graduated;
  $("tpSellBtn").disabled = graduated;
  const isTest = window.NET && window.NET.chainId === 97;
  $("tpPancake").style.display = graduated ? "inline-block" : "none";
  $("tpPancake").href = (isTest ? "https://pancakeswap.finance/swap?chain=bscTestnet&outputCurrency=" : "https://pancakeswap.finance/swap?outputCurrency=") + addr;
  if ($("tpFav")) { const on = isFav(addr); $("tpFav").textContent = on ? "★" : "☆"; $("tpFav").title = on ? "已收藏" : "收藏"; }
  $("tpHint").textContent = graduated ? "已毕业：流动性已永久锁进 0xdead，请到 PancakeSwap 交易" : "";
  await refreshHoldings();
  window.applyI18n && window.applyI18n();
}

async function refreshTokenStats(){
  if (!cur || !curToken) return;
  try {
    const [price, rq, sold, graduated] = await Promise.all([curToken.price(), curToken.realQuote(), curToken.sold(), curToken.graduated()]);
    curData.price = price; curData.rq = rq; curData.sold = sold; curData.graduated = graduated;
    const priceNum = Number(eth.formatEther(price));
    if ($("tpPrice")) $("tpPrice").textContent = graduated ? "见 Pancake" : dispPrice(priceNum);
    if ($("tpMcap")) $("tpMcap").textContent = graduated ? "—" : dispMoney(priceNum * 1e9);
    if ($("tpRaised")) $("tpRaised").textContent = fmt(eth.formatEther(rq)) + " / " + gradBnb;
    const p2 = graduated ? 100 : Math.min(100, Number(eth.formatEther(rq)) / 15 * 100);
    if ($("tpProg")) $("tpProg").textContent = graduated ? "100%" : p2.toFixed(2) + "%";
    if ($("tpState")) $("tpState").textContent = graduated ? "已毕业" : "曲线上";
  } catch {}
}

async function refreshDividend(){
  const btn = $("tpClaim");
  if (!btn) return;
  if (!account || !curToken) { btn.style.display = "none"; return; }
  try {
    const d = await curToken.dividendOf(account);
    if (d > 0n) {
      $("tpClaimAmt").textContent = fmt(eth.formatEther(d), 6) + " " + quoteSym(curQuote);
      btn.style.display = "";
    } else {
      btn.style.display = "none";
    }
  } catch { btn.style.display = "none"; }
}

async function claimDividend(){
  if (!signer) return toast("请先连接钱包", "err");
  const btn = $("tpClaim");
  btn.disabled = true;
  try {
    await ensureChain();
    const t = new eth.Contract(cur, TOKEN_ABI, signer);
    const tx = await t.claimDividend();
    toast("已提交，等待确认…", "ok");
    await tx.wait();
    toast("✅ 分红已领取", "ok");
    await refreshDividend();
    await refreshHoldings();
  } catch (e) {
    toast("领取失败：" + friendlyErr(e), "err");
  }
  btn.disabled = false;
}

async function refreshHoldings(){
  if (!cur || !provider) return;
  const hold = account ? await curToken.balanceOf(account) : 0n;
  $("tpHold").textContent = account ? Number(eth.formatUnits(hold, 18)).toLocaleString() + " " + curData.symbol : "未连接钱包";
  if ($("tpSellBal")) $("tpSellBal").textContent = account ? Number(eth.formatUnits(hold, 18)).toLocaleString() + " " + curData.symbol : "未连接钱包";
  refreshDividend();
  if (!account) { $("tpQuoteBal").textContent = "—"; return; }
  try {
    const bal = curQuote === ZERO ? await provider.getBalance(account)
      : await new eth.Contract(curQuote, ["function balanceOf(address) view returns (uint256)"], provider).balanceOf(account);
    $("tpQuoteBal").textContent = fmt(eth.formatEther(bal), 4) + " " + quoteSym(curQuote);
  } catch {}
}

/* ---------- 交易 ---------- */
async function estimateBuy(){
  if (!cur) return;
  const v = $("tpBuyAmt").value; if (!v) { $("tpBuyOut").textContent = "—"; return; }
  try { const out = await curToken.quoteBuy(eth.parseEther(v)); $("tpBuyOut").textContent = Number(eth.formatUnits(out, 18)).toLocaleString() + " " + curData.symbol; }
  catch { $("tpBuyOut").textContent = "—"; }
}

function fillSell(p){
  if (!account) return $("tpHint").textContent = "请先连接钱包";
  curToken.balanceOf(account).then((h) => {
    const v = (h * BigInt(Math.round(Number(p) * 1000))) / 1000n;
    $("tpSellAmt").value = eth.formatUnits(v, 18);
    estimateSell();
  });
}

function quoteSellOut(tokensIn, realQuote, sold){
  const x = VQ_E18 + realQuote, y = SALE_E18 - sold;
  let out = x - (x * y) / (y + tokensIn);
  if (out > realQuote) out = realQuote;
  return out - (out * FEE_BPS) / BPS;
}

function estimateSell(){
  const v = $("tpSellAmt").value; if (!v) { $("tpSellOut").textContent = "—"; return; }
  try {
    const out = quoteSellOut(eth.parseEther(v), curData.rq, curData.sold);
    $("tpSellOut").textContent = fmt(eth.formatEther(out), 6) + " " + quoteSym(curQuote);
  } catch { $("tpSellOut").textContent = "—"; }
}

async function buy(){
  if (!signer) return $("tpHint").textContent = "请先连接钱包";
  if (curData.graduated) return $("tpHint").textContent = window.t("已毕业，请到 Pancake 交易");
  const amt = $("tpBuyAmt").value; if (!amt) return $("tpHint").textContent = window.t("请输入数量");
  $("tpBuyBtn").disabled = true;
  try {
    await ensureChain();
    const t = new eth.Contract(cur, TOKEN_ABI, signer);
    const w = eth.parseEther(amt);
    if (curQuote === ZERO) {
      const bal = await provider.getBalance(account);
      const need = w + 300000000000000n; // 预留约 0.0003 BNB gas
      if (bal < need) {
        const msg = `余额不足：钱包里有 ${fmt(eth.formatEther(bal), 6)} BNB，本次需要约 ${fmt(eth.formatEther(need), 6)} BNB（含 gas）`;
        $("tpHint").textContent = msg;
        return toast(msg, "err");
      }
    }
    const expected = await t.quoteBuy(w);
    if (expected === 0n) return $("tpHint").textContent = "数额太小，买不到代币";
    const minOut = expected * BigInt(Math.round(100 - slippage)) / 100n;
    $("tpHint").textContent = "等待确认…（最少到手 " + Number(eth.formatUnits(minOut, 18)).toLocaleString() + "）";
    let tx;
    if (curQuote === ZERO) tx = await t.buy(minOut, { value: w });
    else { const ap = await t.approve(cur, w); await ap.wait(); tx = await t.buyWithToken(w, minOut); }
    await tx.wait();
    $("tpHint").textContent = "✅ 买入成功";
    await loadTokenPage(cur); await loadTokens(); $("tpBuyAmt").value = "";
  } catch (e) { $("tpHint").textContent = "失败：" + friendlyErr(e); }
  finally { $("tpBuyBtn").disabled = false; }
}

async function sell(){
  if (!signer) return $("tpHint").textContent = "请先连接钱包";
  if (account) {
    try {
      const h = await new eth.Contract(cur, TOKEN_ABI, provider).balanceOf(account);
      if (h === 0n) { $("tpHint").textContent = "你没有持仓，无法卖出"; return toast("你没有该代币的持仓", "err"); }
    } catch {}
  }
  if (curData.graduated) return $("tpHint").textContent = window.t("已毕业，请到 Pancake 卖出");
  const amt = $("tpSellAmt").value; if (!amt) return $("tpHint").textContent = window.t("请输入数量");
  $("tpSellBtn").disabled = true;
  try {
    await ensureChain();
    const t = new eth.Contract(cur, TOKEN_ABI, signer);
    const w = eth.parseEther(amt);
    const hold = await t.balanceOf(account);
    if (hold < w) return $("tpHint").textContent = "余额不足";
    const [rq, sold] = await Promise.all([t.realQuote(), t.sold()]);
    const expected = quoteSellOut(w, rq, sold);
    if (expected === 0n) return $("tpHint").textContent = "当前卖不出价";
    const minQuote = expected * BigInt(Math.round(100 - slippage)) / 100n;
    $("tpHint").textContent = "等待确认…（最少到手 " + fmt(eth.formatEther(minQuote), 6) + " " + quoteSym(curQuote) + "）";
    const tx = await t.sell(w, minQuote); await tx.wait();
    $("tpHint").textContent = "✅ 卖出成功";
    await loadTokenPage(cur); await loadTokens(); $("tpSellAmt").value = "";
  } catch (e) { $("tpHint").textContent = "失败：" + friendlyErr(e); }
  finally { $("tpSellBtn").disabled = false; }
}

function friendlyErr(e){
  const raw = (e && (e.shortMessage || e.message)) || "未知错误";
  const info = (e && e.info && e.info.error && e.info.error.message) || "";
  const all = raw + " " + info;
  if (/insufficient funds/i.test(all)) return "钱包余额不足（不够支付金额 + gas），请充值或降低数量";
  if (/user rejected|denied/i.test(all)) return "你在钱包里拒绝了这笔交易";
  if (/gas required exceeds|out of gas/i.test(all)) return "gas 不足，请降低数量或提高 gas 上限";
  if (/nonce/i.test(all)) return "交易序号异常，请刷新页面后重试";
  return raw;
}

/* ---------- 交易/持有人面板 ---------- */
function renderTradesPanel(addr){
  const tb = $("tpTrades"), note = $("tpTradeNote");
  const meta = (tradeData?.tokens || {})[String(addr).toLowerCase()] || {};
  if (meta.volume24h !== undefined) $("tpVol24").textContent = dispMoney(Number(eth.formatEther(meta.volume24h)));
  renderHolders(meta.holders || []);
  const list = ((tradeData?.trades || {})[String(addr).toLowerCase()] || []).slice().sort((a, b) => b.b - a.b);
  if (!list.length) {
    tb.innerHTML = '<tr><td colspan="6" class="empty">还没有成交记录</td></tr>';
    note.textContent = "索引服务启动前的成交需要等历史回补完成";
    return;
  }
  tb.innerHTML = list.slice(0, 30).map((t) => {
    const price = Number(t.quote) / Number(t.tokens);
    const ts = t.ts ? new Date(t.ts * 1000).toLocaleString("zh-CN", { month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }) : "#" + t.b;
    return `<tr>
      <td>${esc(ts)}</td>
      <td class="${t.side === "buy" ? "b" : "s"}">${t.side === "buy" ? "买入" : "卖出"}</td>
      <td>${dispPrice(price)}</td>
      <td>${Number(eth.formatUnits(t.tokens, 18)).toLocaleString(undefined, { maximumFractionDigits: 0 })}</td>
      <td>${dispMoney(Number(eth.formatEther(t.quote)))}</td>
      <td><a href="https://bscscan.com/tx/${t.tx}" target="_blank" rel="noopener">${short(t.who)}</a></td>
    </tr>`;
  }).join("");
  note.textContent = window.t("数据来自自建索引器，延迟约 3–10 秒");
  window.applyI18n && window.applyI18n();
}

function renderHolders(list){
  const tb = $("tpHolders");
  if (!list.length) { tb.innerHTML = '<tr><td colspan="4" class="empty">索引器回补中…</td></tr>'; return; }
  const total = 1_000_000_000;
  tb.innerHTML = list.map((h, i) => {
    const bal = Number(eth.formatUnits(h.v, 18));
    return `<tr><td>${i + 1}</td><td><a href="https://bscscan.com/address/${h.a}" target="_blank" rel="noopener">${short(h.a)}</a></td><td>${bal.toLocaleString(undefined, { maximumFractionDigits: 0 })}</td><td>${((bal / total) * 100).toFixed(2)}%</td></tr>`;
  }).join("");
}

/* ---------- 图表：K 线 / 理论曲线 ---------- */
function tradePoints(addr, priceNow){
  const list = ((tradeData?.trades || {})[String(addr).toLowerCase()] || [])
    .filter((t) => t.ts)
    .map((t) => ({ t: t.ts * 1000, p: Number(t.quote) / Number(t.tokens), v: Number(t.quote) / 1e18, side: t.side }))
    .sort((a, b) => a.t - b.t);
  if (list.length && priceNow > 0) list.push({ t: Date.now(), p: priceNow, v: 0, side: null });
  return list;
}

function buildCandles(points, intervalSec){
  const map = new Map();
  for (const pt of points) {
    const k = Math.floor(pt.t / 1000 / intervalSec) * intervalSec;
    const c = map.get(k);
    if (!c) map.set(k, { t: k, o: pt.p, h: pt.p, l: pt.p, c: pt.p, v: pt.v || 0 });
    else { c.h = Math.max(c.h, pt.p); c.l = Math.min(c.l, pt.p); c.c = pt.p; c.v += pt.v || 0; }
  }
  return [...map.values()].sort((a, b) => a.t - b.t);
}

let chartZoom = 150;   // 可见蜡烛数
let chartPan = 0;      // 0 = 最新

const DEFAULT_ZOOM = { 1: 150, 60: 120, 300: 100, 3600: 80, 86400: 60 };

const toMetric = (pBNB) => chartMetric === "mc" ? pBNB * 1e9 : pBNB;   // BNB 计价
function metricLabel(vBNB){
  if (chartMetric === "mc") {
    const usd = vBNB * bnbUsd;
    if (!bnbUsd) return fmtPrice(vBNB * 1e9) + " BNB";
    if (usd >= 1e6) return "$" + (usd / 1e6).toFixed(2) + "M";
    if (usd >= 1e3) return "$" + (usd / 1e3).toFixed(2) + "K";
    return "$" + usd.toFixed(0);
  }
  return dispPrice(vBNB);
}

function drawKline(cv, note, addr, priceNow){
  const points = tradePoints(addr, priceNow).filter((pt) => isFinite(pt.p) && pt.p > 0);
  const interval = Number(chartMode);
  const all = buildCandles(points, interval);
  const dpr = window.devicePixelRatio || 1;
  const w = cv.clientWidth || 600, h = cv.clientHeight || 300;
  cv.width = w * dpr; cv.height = h * dpr;
  const g = cv.getContext("2d");
  g.setTransform(dpr, 0, 0, dpr, 0, 0);
  g.clearRect(0, 0, w, h);

  if (!all.length) {
    g.fillStyle = "#6B5E2A"; g.font = "13px -apple-system,PingFang SC,sans-serif";
    g.fillText("还没有真实成交，切换到「理论曲线」查看定价", 16, h / 2);
    if (note) note.textContent = window.t("K 线需要真实成交数据；当前 0 笔");
    return;
  }

  const total = all.length;
  const count = Math.max(10, Math.min(chartZoom, total));
  chartPan = Math.max(0, Math.min(chartPan, total - count));
  const end = total - chartPan;
  const start = Math.max(0, end - count);
  const candles = all.slice(start, end);

  const pad = { l: 56, r: 14, t: 14, b: 36 };
  const innerW = w - pad.l - pad.r;
  const bodyH = h - pad.t - pad.b;
  const volH = Math.round(bodyH * 0.20);
  const priceH = bodyH - volH - 8;

  let lo = Infinity, hi = -Infinity;
  for (const c of candles) { const l = toMetric(c.l), h = toMetric(c.h); if (l < lo) lo = l; if (h > hi) hi = h; }
  if (!isFinite(lo) || !isFinite(hi) || lo <= 0) { lo = 1e-12; hi = 1e-11; }
  if (hi === lo) { hi *= 1.02; lo *= 0.98; }
  const Y = (p) => pad.t + priceH - ((toMetric(p) - lo) / (hi - lo)) * priceH;

  const slot = innerW / count;
  const bw = Math.max(1, Math.min(18, slot * 0.62));
  cv.__slot = slot;

  // 网格 + 价格刻度
  g.strokeStyle = "rgba(24,26,32,.07)"; g.lineWidth = 1;
  g.fillStyle = "#6B5E2A"; g.font = "10px -apple-system,PingFang SC,sans-serif";
  for (let i = 0; i <= 4; i++) {
    const y = pad.t + (priceH * i) / 4;
    g.beginPath(); g.moveTo(pad.l, y); g.lineTo(w - pad.r, y); g.stroke();
    const pv = hi - ((hi - lo) * i) / 4;
    g.fillText(metricLabel(chartMetric === "mc" ? pv : pv), 2, y + 3);
  }

  const maxV = Math.max(...candles.map((c) => c.v), 1e-18);
  const volTop = pad.t + priceH + 8;

  // 收盘价折线（把每根蜡烛连起来，价格小幅波动时也能看清走势）
  if (candles.length > 1) {
    g.beginPath();
    candles.forEach((c, i) => {
      const x = pad.l + slot * i + slot / 2;
      i ? g.lineTo(x, Y(c.c)) : g.moveTo(x, Y(c.c));
    });
    g.strokeStyle = "rgba(24,26,32,.75)"; g.lineWidth = 1.6; g.stroke();
  }

  candles.forEach((c, i) => {
    const x = pad.l + slot * i + slot / 2;
    const prevClose = i > 0 ? candles[i - 1].c : c.o;
    const up = c.c > c.o || (c.c === c.o && c.c >= prevClose);
    const color = up ? "#0ECB81" : "#F6465D";
    g.strokeStyle = color; g.fillStyle = color;

    // 影线
    g.lineWidth = Math.max(1, Math.min(2, bw * 0.25));
    g.beginPath(); g.moveTo(x, Y(c.h)); g.lineTo(x, Y(c.l)); g.stroke();

    // 实体：缩小时画 1px 细线，放大时画粗蜡烛
    const top = Y(Math.max(c.o, c.c)), bot = Y(Math.min(c.o, c.c));
    if (bw <= 2.2) {
      g.fillRect(x - 0.5, top, 1, Math.max(1, bot - top));
    } else {
      g.fillRect(x - bw / 2, top, bw, Math.max(1.5, bot - top));
    }

    // 成交量柱
    const vh = (c.v / maxV) * volH;
    if (vh > 0.5) g.fillRect(x - Math.max(1, bw / 2), volTop + volH - vh, Math.max(1, bw), vh);
  });

  // 买卖标记（B / S）
  const bucketIndex = new Map();
  candles.forEach((c, i) => bucketIndex.set(c.t, i));
  const marks = points
    .filter((pt) => pt.side && bucketIndex.has(Math.floor(pt.t / 1000 / interval) * interval))
    .slice(-80);
  for (const pt of marks) {
    const idx = bucketIndex.get(Math.floor(pt.t / 1000 / interval) * interval);
    const x = pad.l + slot * idx + slot / 2;
    const y = Y(pt.p) + (pt.side === "buy" ? 9 : -9);
    const buy = pt.side === "buy";
    g.beginPath(); g.arc(x, y, 6, 0, 7);
    g.fillStyle = buy ? "#0ECB81" : "#F6465D"; g.fill();
    g.strokeStyle = "#fff"; g.lineWidth = 1.2; g.stroke();
    g.fillStyle = "#fff"; g.font = "bold 8px -apple-system,sans-serif";
    g.textAlign = "center"; g.textBaseline = "middle";
    g.fillText(buy ? "B" : "S", x, y + 0.5);
    g.textAlign = "start"; g.textBaseline = "alphabetic";
  }

  // 成交量分隔线
  g.strokeStyle = "rgba(24,26,32,.15)";
  g.beginPath(); g.moveTo(pad.l, volTop - 4); g.lineTo(w - pad.r, volTop - 4); g.stroke();

  // 最新价虚线 + 标签
  const last = candles[candles.length - 1];
  const lastIndexedHi = chartMetric === "mc" ? hi / 1e9 : hi;
  const lastIndexedLo = chartMetric === "mc" ? lo / 1e9 : lo;
  const lastUp = candles.length > 1 ? last.c >= candles[candles.length - 2].c : true;
  g.beginPath(); g.setLineDash([4, 4]);
  g.moveTo(pad.l, Y(last.c)); g.lineTo(w - pad.r, Y(last.c));
  g.strokeStyle = lastUp ? "#0ECB81" : "#F6465D"; g.lineWidth = 1; g.stroke(); g.setLineDash([]);
  const label = metricLabel(toMetric(last.c));
  g.fillStyle = lastUp ? "#0ECB81" : "#F6465D";
  g.fillRect(w - pad.r - 68, Y(last.c) - 8, 66, 16);
  g.fillStyle = "#fff"; g.font = "10px -apple-system,PingFang SC,sans-serif";
  g.fillText(label, w - pad.r - 64, Y(last.c) + 3);

  // 时间刻度
  g.fillStyle = "#6B5E2A";
  const fmtT = (sec) => { const d = new Date(sec * 1000); return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}:${String(d.getSeconds()).padStart(2, "0")}`; };
  g.fillText(fmtT(candles[0].t), pad.l, h - 10);
  if (candles.length > 1) g.fillText(fmtT(candles[candles.length - 1].t), w - pad.r - 56, h - 10);

  if (note) note.textContent = `${candles.length}/${total} 根 · ${chartMetric === "mc" ? "市值" : "价格"} ${metricLabel(toMetric(last.c))} · 高 ${metricLabel(lastIndexedHi)} · 低 ${metricLabel(lastIndexedLo)} · ${interval}秒/根`;
}

function drawTokenChart(){
  const cv = $("tpChart"); if (!cv) return;
  if (!cur || $("tokenView").classList.contains("hidden")) return;
  if (cv.clientWidth < 40) {
    if (chartRetry < 10) { chartRetry++; requestAnimationFrame(drawTokenChart); }
    return;
  }
  chartRetry = 0;
  if (chartMode === "curve") {
    drawCurve(cv, $("tpNote"), curData.sold, curData.price, curData.graduated);
  } else {
    drawKline(cv, $("tpNote"), cur, curData.graduated ? 0 : Number(eth.formatEther(curData.price)));
  }
}

/* ---------- 曲线图 ---------- */
function priceAt(f){
  const x0 = Number(eth.formatEther(VQ_E18)), y0 = Number(eth.formatEther(SALE_E18));
  const d = Math.max(1e-9, 1 - Math.min(f, 0.995));
  return x0 / (y0 * d * d);
}

function drawCurve(cv, note, sold, priceNow, graduated){
  if (!cv) return;
  const dpr = window.devicePixelRatio || 1;
  const w = cv.clientWidth || 600, h = cv.clientHeight || 300;
  cv.width = w * dpr; cv.height = h * dpr;
  const g = cv.getContext("2d");
  g.setTransform(dpr, 0, 0, dpr, 0, 0);
  g.clearRect(0, 0, w, h);

  const fNow = Math.min(1, Number(eth.formatUnits(sold, 18)) / SALE);
  const pNow = Number(eth.formatEther(priceNow));
  const maxF = 0.95, N = 100;
  const pts = [];
  for (let i = 0; i <= N; i++) { const f = (maxF * i) / N; pts.push({ f, p: priceAt(f) }); }

  const pad = { l: 46, r: 14, t: 16, b: 26 };
  const ymin = Math.log10(pts[0].p), ymax = Math.log10(pts[N].p);
  const X = (f) => pad.l + (f / maxF) * (w - pad.l - pad.r);
  const Y = (p) => h - pad.b - ((Math.log10(p) - ymin) / (ymax - ymin)) * (h - pad.t - pad.b);

  g.strokeStyle = "rgba(24,26,32,.08)"; g.lineWidth = 1;
  for (let i = 0; i <= 4; i++) {
    const y = pad.t + ((h - pad.t - pad.b) * i) / 4;
    g.beginPath(); g.moveTo(pad.l, y); g.lineTo(w - pad.r, y); g.stroke();
  }

  g.beginPath(); g.moveTo(X(0), h - pad.b);
  pts.forEach((q) => g.lineTo(X(q.f), Y(q.p)));
  g.lineTo(X(maxF), h - pad.b); g.closePath();
  const grad = g.createLinearGradient(0, pad.t, 0, h - pad.b);
  grad.addColorStop(0, "rgba(240,185,11,.5)"); grad.addColorStop(1, "rgba(240,185,11,0)");
  g.fillStyle = grad; g.fill();

  g.beginPath();
  pts.forEach((q, i) => (i ? g.lineTo(X(q.f), Y(q.p)) : g.moveTo(X(q.f), Y(q.p))));
  g.strokeStyle = "#181A20"; g.lineWidth = 2.2; g.stroke();

  if (!graduated) {
    const cy = Y(priceAt(fNow));
    g.beginPath(); g.setLineDash([4, 4]);
    g.moveTo(X(fNow), cy); g.lineTo(X(fNow), h - pad.b);
    g.strokeStyle = "rgba(24,26,32,.35)"; g.lineWidth = 1; g.stroke(); g.setLineDash([]);
    g.beginPath(); g.arc(X(fNow), cy, 5, 0, 7);
    g.fillStyle = "#F0B90B"; g.fill(); g.strokeStyle = "#181A20"; g.lineWidth = 2; g.stroke();
  }

  g.fillStyle = "#6B5E2A"; g.font = "10px -apple-system,PingFang SC,sans-serif";
  g.fillText(priceAt(0).toExponential(1), 4, h - pad.b + 2);
  g.fillText(priceAt(maxF).toExponential(1), 4, pad.t + 4);
  g.fillText("0%", pad.l, h - 8);
  g.fillText("50%", X(maxF / 2) - 8, h - 8);
  g.fillText("95%", w - pad.r - 16, h - 8);

  if (note) note.textContent = graduated
    ? "已毕业：流动性已迁到 Pancake，曲线交易关闭"
    : `当前 ${dispPrice(pNow)} · 进度 ${(fNow * 100).toFixed(2)}% · 到 50% 约 ${dispPrice(priceAt(0.5))} · 到 95% 约 ${dispPrice(priceAt(0.95))}`;
}



/* ---------- V19 机制模块展示与领取 ---------- */
const MOD_READ_SIGS = [
  "function totalVolume() view returns (uint256)","function holdDays() view returns (uint256)",
  "function maxMembers() view returns (uint256)","function totalDistributed() view returns (uint256)",
  "function totalWins() view returns (uint256)","function lastWinner() view returns (address)",
  "function pendingWinner() view returns (address)","function charity() view returns (address)",
  "function hits() view returns (uint256)","function executeCount() view returns (uint256)",
  "function topCount() view returns (uint256)","function creator() view returns (address)",
  "function every() view returns (uint256)","function counter() view returns (uint256)",
  "function pot() view returns (uint256)","function lastPrize() view returns (uint256)","function claimable(address) view returns (uint256)","function accPerShare() view returns (uint256)",
  "function round() view returns (uint256)","function periodStart() view returns (uint256)",
  "function period() view returns (uint256)","function impl() view returns (address)",
  "function threshold() view returns (uint256)","function triggered() view returns (bool)",
  "function memberCount() view returns (uint256)","function undistributed() view returns (uint256)",
  "function graduated() view returns (bool)","function totalBnbUsed() view returns (uint256)",
  "function pending(address) view returns (uint256)","function eligible(address) view returns (bool)",
];
const MOD_IFACE = new ethers.Interface(MOD_READ_SIGS);

const fmtBNB = (v) => Number(eth.formatEther(v || 0n)).toFixed(4).replace(/0+$/, "").replace(/\.$/, "");
const shortA = (a) => (a && a !== ZERO) ? (a.slice(0, 6) + "…" + a.slice(-4)) : "—";

function moduleKind(vals){
  if (vals.totalVolume !== undefined) return "volumeRank";
  if (vals.holdDays !== undefined) return "streak";
  if (vals.maxMembers !== undefined) return "earlyBird";
  if (vals.totalDistributed !== undefined) return "dividend";
  if (vals.totalWins !== undefined) return "luckyBlock";
  if (vals.lastWinner !== undefined) return "jackpot";
  if (vals.pendingWinner !== undefined) return "priceLadder";
  if (vals.charity !== undefined) return "charity";
  if (vals.hits !== undefined) return "milestone";
  if (vals.executeCount !== undefined) return "buyback";
  if (vals.topCount !== undefined) return "holderRank";
  if (vals.creator !== undefined) return "creatorFee";
  return null;
}

async function renderTokenModules(addr){
  const box = $("tpModules"), body = $("tpModulesBody");
  if (!box || !body) return;
  // V19（主网旧）/ V2（测试网 + 主网新注册表）都有机制模块
  const Z = "0x0000000000000000000000000000000000000000";
  let tokFactory = "";
  try {
    const t = new eth.Contract(addr, ["function factory() view returns (address)"], provider);
    tokFactory = String(await t.factory() || "").toLowerCase();
  } catch {}
  let cfg = null;
  try { if (window.loadV2Config) cfg = await window.loadV2Config(); } catch {}
  const v19Fact = String((window.NET && window.NET.v19) || "0x008acdd9b294f854f4b504755e33221663e0fec3").toLowerCase();
  const knownFacts = [v19Fact];
  if (cfg && cfg.mainnet && cfg.mainnet.factory) knownFacts.push(String(cfg.mainnet.factory).toLowerCase());
  if (cfg && cfg.testnet && cfg.testnet.factory) knownFacts.push(String(cfg.testnet.factory).toLowerCase());
  if (!tokFactory || !knownFacts.includes(tokFactory)) { box.classList.add("hidden"); return; }
  box.classList.remove("hidden");

  const t2 = new eth.Contract(addr, ["function modules(uint256) view returns (address)"], provider);
  const mods = [];
  for (let i = 0; i < 4; i++) {
    try { const mm = await t2.modules(i); if (!mm || mm === ZERO) break; mods.push(mm); } catch { break; }
  }
  if (!mods.length) { body.innerHTML = `<p class="hint">这个币没有挂机制模块。</p>`; return; }

  // V2：代理 impl → 模块 id（按链取对应的实现地址表）
  let implToId = {};
  try {
    let reg = null;
    if (cfg && cfg.mainnet && String(cfg.mainnet.factory || "").toLowerCase() === tokFactory) reg = cfg.mainnet.modules;
    else if (cfg && cfg.testnet && String(cfg.testnet.factory || "").toLowerCase() === tokFactory) reg = cfg.testnet.modules;
    if (reg) implToId = Object.fromEntries(Object.entries(reg).map(([id, a]) => [String(a).toLowerCase(), id]));
  } catch (e) { console.warn("[1meme] impl 映射失败", e); }

  // 一次 multicall 读完所有模块的展示字段（pending/eligible 带当前账户）
  const calls = [], callMeta = [];
  for (const mm of mods) {
    for (const sig of MOD_READ_SIGS) {
      let cd;
      const fname = sig.replace("function ", "").split("(")[0];
      try { cd = MOD_IFACE.encodeFunctionData(fname, (fname === "pending" || fname === "eligible" || fname === "claimable") ? [account || ZERO] : []); }
      catch { continue; }
      callMeta.push({ mm, sig });
      calls.push({ target: mm, allowFailure: true, callData: cd });
    }
  }
  let results = [];
  try {
    const mc = new eth.Contract(MULTICALL3, MC_ABI, provider);
    results = await mc.aggregate3.staticCall(calls);
  } catch (e) { console.warn("[1meme] 模块读取失败", e); }
  const perMod = {};
  results.forEach((r, idx) => {
    const { mm, sig } = callMeta[idx] || {};
    if (!r || !r.success || !mm) return;
    try {
      const name = sig.replace("function ", "").split("(")[0];
      const v = MOD_IFACE.decodeFunctionResult(name, r.returnData);
      const vals = perMod[mm] || (perMod[mm] = {});
      vals[name] = Array.isArray(v) ? v[0] : v;
    } catch {}
  });

  let html = "";
  const V2_LIVE_DIV = ["holderShare","buyCountShare","buySpendShare","seasonPoints","antiPaperHand","decayDividend"];
  const V2_WEEKLY = ["refRank","teamGradBonus","volumeRank"];
  const V2_NAME = { holderShare: "💰 持仓分红", buyCountShare: "🔢 按次分红", buySpendShare: "💸 按花费分红", seasonPoints: "🏅 积分赛季", antiPaperHand: "🧻 纸手惩罚", decayDividend: "⏳ 衰减分红", refRank: "👥 师徒榜", teamGradBonus: "🎖 团队奖", volumeRank: "📊 交易量排行" };
  mods.forEach((mm) => {
    const vals = perMod[mm] || {};
    const mid = implToId[String(vals.impl || "").toLowerCase()] || null;
    const kind = (mid && (V2_LIVE_DIV.includes(mid) || V2_WEEKLY.includes(mid))) ? ("v2:" + mid) : moduleKind(vals);
    const rows = [];
    const btn = [];
    if (String(kind).startsWith("v2:")) {
      const id2 = String(kind).slice(3);
      if (V2_LIVE_DIV.includes(id2)) {
        rows.push(`实时分红 · 我可领 <b>${fmtBNB(vals.claimable)}</b> BNB`);
        if (account && vals.claimable > 0n) btn.push(`<button class="mini primary mc-btn" onclick="claimModule('${mm}')">领取分红</button>`);
        if (vals.pot !== undefined) rows.push(`待分税池 <b>${fmtBNB(vals.pot)}</b> BNB`);
      } else {
        const next = vals.periodStart && vals.period ? BigInt(vals.periodStart) + BigInt(vals.period) : 0n;
        const now = BigInt(Math.floor(Date.now() / 1000));
        const left = next > now ? Number(next - now) : 0;
        rows.push(`第 <b>${vals.round}</b> 轮${next > 0n ? ` · 距结算 <b>${Math.ceil(left / 3600)}</b> 小时` : " · 已到结算期（下一笔交易触发）"}`);
        if (vals.pot !== undefined) rows.push(`当期税池 <b>${fmtBNB(vals.pot)}</b> BNB`);
        rows.push(`<div class="top3-${mm.slice(2, 10)}"></div>`);
        // 前三名（异步补渲染）
        loadTop3(mm, id2, body).then((top3) => {
          if (top3 && top3.length) {
            const q = body.querySelector(`.top3-${mm.slice(2, 10)}`);
            if (q) q.innerHTML = top3.map((x, i) => `<div class="mc-row">${["🥇","🥈","🥉"][i]} <b>${shortA(x.a)}</b> ${id2 === "refRank" ? `${x.v} 人` : fmtBNB(x.v)}</div>`).join("");
          }
        });
      }
    } else if (kind === "dividend") {
      rows.push(`已分配 <b>${fmtBNB(vals.totalDistributed)}</b> BNB` + (vals.undistributed > 0n ? ` · 待分 <b>${fmtBNB(vals.undistributed)}</b>` : ""));
      rows.push(`我可领 <b>${fmtBNB(vals.pending)}</b> BNB`);
      if (account && vals.pending > 0n) btn.push(`<button class="mini primary mc-btn" onclick="claimModule('${mm}')">领取</button>`);
    } else if (kind === "earlyBird") {
      rows.push(`前 <b>${vals.maxMembers}</b> 名 · 已入 <b>${vals.memberCount}</b>`);
      rows.push(`我可领 <b>${fmtBNB(vals.pending)}</b> BNB`);
      if (account && vals.pending > 0n) btn.push(`<button class="mini primary mc-btn" onclick="claimModule('${mm}')">领取</button>`);
    } else if (kind === "streak") {
      rows.push(`连续持有 <b>${vals.holdDays}</b> 天`);
      rows.push(`我的状态 <b>${vals.eligible ? "✅ 已达标" : "⏳ 未达标"}</b>`);
      rows.push(`我可领 <b>${fmtBNB(vals.pending)}</b> BNB`);
      if (account && vals.pending > 0n) btn.push(`<button class="mini primary mc-btn" onclick="claimModule('${mm}')">领取</button>`);
    } else if (kind === "volumeRank") {
      rows.push(`毕业 <b>${vals.graduated ? "✅ 已结算" : "⏳ 未毕业"}</b> · 累计量 <b>${fmtBNB(vals.totalVolume)}</b> BNB`);
      rows.push(`我可领 <b>${fmtBNB(vals.pending)}</b> BNB`);
      if (account && vals.pending > 0n) btn.push(`<button class="mini primary mc-btn" onclick="claimModule('${mm}')">领取</button>`);
    } else if (kind === "jackpot") {
      rows.push(`每 <b>${vals.every}</b> 笔开奖 · 已累计 <b>${vals.counter}</b> 笔`);
      rows.push(`奖池 <b>${fmtBNB(vals.pot)}</b> BNB`);
      if (vals.lastWinner && vals.lastWinner !== ZERO) rows.push(`上次中奖 <b>${shortA(vals.lastWinner)}</b> · <b>${fmtBNB(vals.lastPrize)}</b> BNB`);
    } else if (kind === "luckyBlock") {
      rows.push(`每 <b>${vals.every}</b> 个区块开奖`);
      rows.push(`奖池 <b>${fmtBNB(vals.pot)}</b> BNB · 已开 <b>${vals.totalWins}</b> 次`);
    } else if (kind === "priceLadder") {
      rows.push(`状态 <b>${vals.triggered ? "🎉 已触发" : "⏳ 未触发"}</b>`);
      rows.push(`奖池 <b>${fmtBNB(vals.pot)}</b> BNB`);
    } else if (kind === "charity") {
      rows.push(`自动捐给 <b>${shortA(vals.charity)}</b>`);
    } else if (kind === "milestone") {
      rows.push(`门槛 <b>${fmtBNB(vals.threshold)}</b> BNB · 已达成 <b>${vals.hits}</b> 次`);
    } else if (kind === "buyback") {
      rows.push(`已执行 <b>${vals.executeCount}</b> 次 · 累计 <b>${fmtBNB(vals.totalBnbUsed)}</b> BNB`);
      if (account) btn.push(`<button class="mini primary mc-btn" onclick="executeBuyback('${mm}')">执行回购</button>`);
    } else if (kind === "holderRank") {
      rows.push(`已记录 <b>${vals.topCount}</b> 名买家`);
    } else if (kind === "creatorFee") {
      rows.push(`分给 <b>${shortA(vals.creator)}</b>`);
    } else {
      rows.push(`<b>${mm.slice(0, 8)}…</b>`);
    }
    const NAME = (String(kind).startsWith("v2:") ? (V2_NAME[String(kind).slice(3)] || "⚙️ 模块") : ({ volumeRank: "🏅 交易量排行", streak: "📅 持有打卡", earlyBird: "🥇 早期买家", dividend: "💰 持币分红", luckyBlock: "🍀 幸运区块", jackpot: "🎰 抽奖", priceLadder: "📈 价格里程碑", charity: "💚 慈善", milestone: "🎯 里程碑", buyback: "🔥 回购销毁", holderRank: "🏆 排行榜", creatorFee: "👤 创作者分成" }[kind] || "⚙️ 模块"));
    html += `<div class="mod-card"><div class="mc-name">${NAME}</div>${rows.map((r) => `<div class="mc-row">${r}</div>`).join("")}${btn.join("")}</div>`;
  });
  body.innerHTML = html || `<p class="hint">读取失败，稍后刷新试试。</p>`;
}

async function loadTop3(proxy, id, body){
  try {
    const arrName = id === "refRank" ? "recruiters" : "members";
    const valName = id === "refRank" ? "invites" : (id === "teamGradBonus" ? "teamVolume" : "volume");
    const M = new eth.Contract(proxy, [
      `function ${arrName}(uint256) view returns (address)`,
      `function ${valName}(address) view returns (uint256)`,
    ], provider);
    const rows = [];
    for (let i = 0; i < 60; i++) {
      let a;
      try { a = await M[arrName](i); } catch { break; }
      if (!a || a === ZERO) break;
      try { rows.push({ a, v: BigInt(await M[valName](a)) }); } catch {}
    }
    return rows.filter((r) => r.v > 0n).sort((x, y) => (x.v < y.v ? 1 : -1)).slice(0, 3);
  } catch { return []; }
}

const fmtTok = (n) => Number(eth.formatEther(n)).toLocaleString(undefined, { maximumFractionDigits: 0 });

async function renderLiquidate(addr){
  const box = $("tpLiquidate"), body = $("tpLiquidateBody");
  if (!box || !body) return;
  const t = new eth.Contract(addr, [
    "function graduated() view returns (bool)",
    "function balanceOf(address) view returns (uint256)",
    "function liqThreshold() view returns (uint256)",
    "function transferTaxBps() view returns (uint256)",
  ], provider);
  let g, acc, thr, ttax = 0n;
  try { [g, acc, thr, ttax] = await Promise.all([t.graduated(), t.balanceOf(addr), t.liqThreshold(), t.transferTaxBps()]); }
  catch { box.classList.add("hidden"); return; }
  if (!g || thr === 0n) { box.classList.add("hidden"); return; }
  box.classList.remove("hidden");
  // 税币属性补充到税率栏
  if (ttax > 0n && $("tpTaxRate")) {
    const base = $("tpTaxRate").textContent;
    if (!base.includes("转账")) $("tpTaxRate").textContent = `${base}（转账 ${Number(ttax) / 100}%）`;
  }
  const need = thr > acc ? thr - acc : 0n;
  body.innerHTML = `DEX 每笔交易按转账税自动攒税代币：已累积 <b>${fmtTok(acc)}</b> 枚${
    need > 0n ? ` · 距清算阈值还差 <b>${fmtTok(need)}</b> 枚（攒够由机器人/任何人清算）`
    : " · 已达清算阈值 ✅（点下面按钮或等机器人自动清算）"}\
    <br/><button id="liqBtn" class="btn primary small" type="button">立即清算 → 税换 BNB 进分红池</button>`;
  const btn = $("liqBtn");
  if (btn) btn.onclick = async () => {
    if (!signer) return toast("请先连接钱包", "err");
    const c = new eth.Contract(addr, ["function liquidate() returns (uint256)"], signer);
    try {
      const tx = await c.liquidate();
      toast("已提交清算，等待上链…", "ok");
      await tx.wait();
      toast("✅ 清算完成：税代币已换 BNB 并进分红池", "ok");
      renderLiquidate(addr); renderTokenModules(addr);
    } catch (e) {
      toast("清算失败：" + String(e.shortMessage || e.message).slice(0, 60), "err");
    }
  };
}

window.claimModule = async (mod) => {
  if (!signer) return toast("请先连接钱包", "err");
  try {
    const c = new eth.Contract(mod, ["function claim()"], signer);
    const tx = await c.claim();
    toast("已提交，等待上链…", "ok");
    await tx.wait();
    toast("✅ 领取成功", "ok");
    if (cur) renderTokenModules(cur);
  } catch (e) { toast("领取失败：" + (e.shortMessage || e.message).slice(0, 80), "err"); }
};

window.executeBuyback = async (mod) => {
  if (!signer) return toast("请先连接钱包", "err");
  try {
    const c = new eth.Contract(mod, ["function execute()"], signer);
    const tx = await c.execute();
    toast("已提交，等待上链…", "ok");
    await tx.wait();
    toast("✅ 回购执行完成", "ok");
    if (cur) renderTokenModules(cur);
  } catch (e) { toast("执行失败：" + (e.shortMessage || e.message).slice(0, 80), "err"); }
};

/* ---------- AI 代币解读 ---------- */
const aiReadCache = new Map();

async function explainToken(addr, question){
  const body = $("aiReadBody");
  if (!body) return;
  const key = String(addr).toLowerCase() + "|" + (question || "");
  if (!question && aiReadCache.has(key)) { body.innerHTML = aiReadCache.get(key); return; }
  body.innerHTML = `<div class="ai-loading">读取链上参数中…</div>`;
  try {
    const r = await fetch("/api/ai/token", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ token: addr, question: question || "" }),
    });
    const d = await r.json();
    if (!d.ok) {
      body.innerHTML = `<div class="ai-loading">${d.error === "not_1meme" ? "这个地址不是 1meme 发的币，读不到参数。" : "读取失败，稍后再试。"}</div>`;
      return;
    }
    const p = d.profile || {};
    const pills = (p.modules || []).map((id) => `<span class="ms-pill">${id}</span>`).join("");
    const tax = p.tax ? `税 买 ${p.tax.buy}% / 卖 ${p.tax.sell}%` : "";
    const stats = [tax, `已募 ${p.raisedBnb} / ${p.gradBnb} BNB`, p.graduated ? "已毕业" : "曲线中"]
      .filter(Boolean).join("　·　");
    const html = `${pills ? `<div class="mod-pills">${pills}</div>` : ""}
      <div class="ai-stats">${stats}</div>
      <div class="ai-analysis">${esc(d.analysis || "（暂无解读）")}</div>`;
    if (!question) aiReadCache.set(key, html);
    body.innerHTML = html;
  } catch (e) {
    body.innerHTML = `<div class="ai-loading">网络异常，稍后再试。</div>`;
  }
}

init();
// 页面加载即按已保存语言翻译一遍（此前只在手动切换时才翻译，刷新后英文会变回中文）
window.applyI18n && window.applyI18n();
