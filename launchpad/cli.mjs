#!/usr/bin/env node
// 1meme CLI —— Agent ID 发币命令行（供 AI Agent / 币安 Agentic Wallet 使用）
// 用法：
//   node 1meme-cli.mjs launch --json '<spec>' [--yes]
// spec = { from, name, symbol, desc?, tax:{buyTaxBps,sellTaxBps}, modules:[{id,params}], agentWindow? }
// 流程：调 1meme API 生成 calldata → baw 预览 → （--yes）baw 执行 → 用户在币安 App 确认
import { spawnSync } from 'node:child_process';

const API = process.env.ONE_MEME_API || 'https://1meme.meme';

function err(msg) { console.error('❌ ' + msg); process.exit(1); }
function hasBin(name) { try { return spawnSync(name, ['--version'], { encoding: 'utf8' }).status === 0; } catch { return false; } }

/// 从 baw 读取当前登录钱包的地址（不用用户手填）
function readWalletAddress() {
  const r = run('baw', ['wallet', 'address', '--json']);
  if (r.code !== 0) return null;
  const text = (r.out || '') + (r.errOut || '');
  try {
    const j = JSON.parse(r.out);
    const found = [];
    const walk = (o) => {
      if (typeof o === 'string' && /^0x[0-9a-fA-F]{40}$/.test(o)) found.push(o);
      else if (o && typeof o === 'object') for (const v of Object.values(o)) walk(v);
    };
    walk(j);
    if (found.length) return found[0];
  } catch {}
  const m = text.match(/0x[0-9a-fA-F]{40}/);
  return m ? m[0] : null;
}

/// 本地图片上传：读文件 → base64 → POST /api/upload → 绝对 URL
async function uploadLocalImage(file) {
  const fsMod = await import('node:fs');
  const pathMod = await import('node:path');
  if (!fsMod.existsSync(file)) err('图片不存在：' + file);
  const buf = fsMod.readFileSync(file);
  if (buf.length > 3 * 1024 * 1024) err('图片超过 3MB，请压缩后再试');
  const ext = String(pathMod.extname(file)).toLowerCase().replace('.', '');
  const mime = ({ png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp' })[ext];
  if (!mime) err('只支持 png / jpg / jpeg / gif / webp（SVG 不允许）');
  const dataUrl = 'data:' + mime + ';base64,' + buf.toString('base64');
  const r = await fetch(API + '/api/upload', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ dataUrl }) });
  const j = await r.json();
  if (!j.ok) err('图片上传失败：' + (j.error || r.status) + (j.error === 'rate_limited' ? '（每小时最多 30 张）' : ''));
  const url = /^https?:\/\//.test(j.url) ? j.url : API.replace(/\/$/, '') + j.url;
  console.log('  头像已上传：' + url);
  return url;
}

function run(cmd, args) {
  const r = spawnSync(cmd, args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  return { code: r.status, out: r.stdout || '', errOut: r.stderr || '' };
}

async function main() {
  const argv = process.argv.slice(2);
  const sub = argv[0];
  if (sub === 'skill') { console.log('技能文档：' + API + '/skill.md'); return; }
  if (sub === 'check') {
    const i = argv.indexOf('--json');
    if (i < 0) err('用法：node 1meme-cli.mjs check --json \'{"modules":[{"id":"dividend"}],"tax":{"buyTaxBps":200}}\'');
    let spec; try { spec = JSON.parse(argv[i + 1]); } catch (e) { err('JSON 解析失败：' + e.message); }
    const r = await fetch(API + '/api/v2/check-combo', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ modules: spec.modules || [], tax: spec.tax || {} }) });
    const j = await r.json();
    console.log(j.ok ? '✅ 组合可用' : '❌ 组合有问题');
    (j.errors || []).forEach((e) => console.log('  ✗ ' + e));
    (j.warnings || []).forEach((w) => console.log('  ! ' + w));
    (j.accepted || []).forEach((m) => console.log('  · ' + m.id + '（' + m.name + '）'));
    if (!j.ok) process.exit(2);
    return;
  }
  if (sub === 'idea') {
    const i = argv.indexOf('--json');
    if (i < 0) err('用法：node 1meme-cli.mjs idea --json \'{"idea":"玩法描述","contact":"@tg 或邮箱","consent":true}\'');
    let spec; try { spec = JSON.parse(argv[i + 1]); } catch (e) { err('JSON 解析失败：' + e.message); }
    if (!spec.idea) err('idea 必填');
    if (!spec.contact) err('contact 必填（先征得用户同意再提交）');
    if (!spec.consent) err('必须在用户同意后调用，并传 consent:true');
    const r = await fetch(API + '/api/ideas', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ text: String(spec.idea).slice(0, 2000), contact: String(spec.contact).slice(0, 200), modules: spec.modules || [], consent: true, wallet: spec.wallet || '' }),
    });
    const j = await r.json();
    if (j.ok) console.log('✅ 已提交' + (j.duplicate ? '（同样想法之前提交过，已去重）' : '') + '，编号 ' + (j.id || '-'));
    else err('提交失败：' + (j.error || r.status) + (j.error === 'rate_limited' ? '（每小时最多 5 条）' : ''));
    return;
  }
  if (sub === 'info') {
    const addr = argv[1];
    if (!addr) err('用法：node 1meme-cli.mjs info <token>');
    console.log('币地址：' + addr);
    console.log('详情页：' + API + '/#/t/' + addr);
    return;
  }
  if (sub === 'launch') {
    const iJson = argv.indexOf('--json');
    const specRaw = iJson >= 0 ? argv[iJson + 1] : '';
    if (!specRaw) err('用法：node 1meme-cli.mjs launch --json \'{"name":"...","symbol":"...","tax":{...},"modules":[...]}\' [--img /path/logo.png] [--yes]');
    let spec;
    try { spec = JSON.parse(specRaw); } catch (e) { err('spec JSON 解析失败：' + e.message); }
    const yes = argv.includes('--yes');
    let { from } = spec;
    const { name, symbol } = spec;
    if (!/^0x[0-9a-fA-F]{40}$/.test(from || '')) {
      const auto = hasBin('baw') ? readWalletAddress() : null;
      if (auto) { from = auto; console.log('  已从币安钱包自动读取地址：' + from); }
    }
    if (!/^0x[0-9a-fA-F]{40}$/.test(from || '')) {
      err('读不到你的钱包地址。两种办法：① 先登录 baw（baw auth signin）再重试；② 在 spec 里加 "from":"0x你的地址"');
    }
    if (!name || !symbol) err('spec.name / spec.symbol 必填');

    console.log('◆ 1meme 发币');
    console.log('  名称：' + name + ' | 符号：' + symbol + ' | 钱包：' + from);
    // 头像：--img <本地路径> 优先，其次 spec.img（URL）
    const iImg = argv.indexOf('--img');
    let imgUrl = spec.img || '';
    if (iImg >= 0 && argv[iImg + 1]) imgUrl = await uploadLocalImage(argv[iImg + 1]);
    // 毕业线：默认 15 BNB；spec.gradBnb 可指定（0.001–1000 BNB）
    const gradBnb = spec.gradBnb !== undefined ? Number(spec.gradBnb) : undefined;
    const body = {
      user: from, name, symbol,
      meta: JSON.stringify({ desc: spec.desc || '', img: imgUrl, x: spec.x || '', tg: spec.tg || '', web: spec.web || '' }),
      tax: (spec.tax && typeof spec.tax === 'object') ? spec.tax : {},
      modules: Array.isArray(spec.modules) ? spec.modules : [],
    };
    if (spec.agentWindow) body.agentWindow = Number(spec.agentWindow);
    if (Number.isFinite(gradBnb) && gradBnb > 0) body.gradBnb = gradBnb;

    // 模块名解析：支持 id 或中文名（从线上 modules.json 取映射）
    if (Array.isArray(body.modules) && body.modules.length) {
      try {
        const mr = await fetch(API + '/modules.json', { headers: { 'accept': 'application/json' } });
        if (mr.ok) {
          const cat = await mr.json();
          const byName = new Map();
          for (const m of (cat.modules || [])) { byName.set(String(m.name).trim(), m.id); byName.set(m.id, m.id); }
          body.modules = body.modules.map((m) => {
            const key = String(m && m.id || '').trim();
            const id = byName.get(key);
            if (!id) { console.log('  ⚠️  不认识的模块：' + key + '（已跳过）'); return null; }
            return { id, params: (m.params && typeof m.params === 'object') ? m.params : {} };
          }).filter(Boolean);
        }
      } catch (e) { console.log('  ⚠️  模块库读取失败，按 id 原样提交：' + String(e.message || e).slice(0, 60)); }
    }

    console.log('  正在生成链上指令…');
    const r = await fetch(API + '/api/ai/launch-payload', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body, (k, v) => (typeof v === 'bigint' ? v.toString() : v)),
    });
    const j = await r.json();
    if (!j.ok) err('生成失败：' + (j.error || r.status));
    console.log('  目标合约：' + j.to);
    console.log('  创建费：' + (Number(j.value) / 1e18) + ' BNB');
    console.log('  预期币地址：' + j.predicted + (j.predicted.toLowerCase().endsWith('1111') ? '（尾号 1111 ✓）' : ''));
    if (j.gradBnb !== undefined) console.log('  毕业线：' + j.gradBnb + ' BNB' + (gradBnb === undefined ? '（默认）' : ''));
    if (j.agentWindow) console.log('  Agent ID 专属窗口：' + j.agentWindow + ' 分钟（到期后所有人可买）');
    else console.log('  内盘：永久仅 Agent ID 钱包可买');
    const want = Array.isArray(spec.modules) ? spec.modules.length : 0;
    if (typeof j.modules === 'number' && j.modules < want) {
      console.log('  ⚠️  你要求 ' + want + ' 个模块，实际只挂上 ' + j.modules + ' 个（模块 id 需与 https://1meme.meme/modules.html 一致，每币上限 4 个）');
    } else {
      console.log('  模块：' + j.modules + ' 个');
    }

    if (!hasBin('baw')) {
      err('本机没有 baw（Binance Agentic Wallet CLI）。安装：npm i -g @binance/agentic-wallet，然后登录后重试。');
    }
    console.log('  正在 baw 预览（可能需要在币安 App 确认）…');
    // 部署一个币约需 5.1M gas（内核 25KB 每次都要部署），baw 默认仿真上限约 5M 会误报 deploy failed；
    // 这里固定带一个安全上限（只是天花板，用不掉的 gas 会退）。可用 --gas 覆盖。
    const iGas = argv.indexOf('--gas');
    const gasLimit = String(Math.max(21000, Math.min(15000000, Number((iGas >= 0 ? argv[iGas + 1] : '') || 6000000))));
    console.log('  gas 上限：' + gasLimit + '（部署内核约需 5.1M）');
    const pv = run('baw', ['contract-call', 'preview', '--binanceChainId', '56', '--from', from, '--to', j.to, '--value', String(j.value), '--inputData', j.data, '--gasLimit', gasLimit, '--json']);
    if (pv.code !== 0) err('baw preview 失败：' + (pv.errOut || pv.out).slice(0, 300));
    let reqId = null;
    try {
      const pj = JSON.parse(pv.out);
      reqId = (pj.result && pj.result.requestId) || pj.requestId || null;
    } catch {}
    if (!reqId) {
      console.log('  preview 输出：' + pv.out.slice(0, 300));
      err('没有拿到 requestId，请把上面输出发给我们排查');
    }
    console.log('  preview requestId：' + reqId);
    if (!yes) { console.log('  确认无误后运行：node 1meme-cli.mjs exec --requestId ' + reqId); return; }
    const ex = run('baw', ['contract-call', 'execute', '--requestId', reqId, '--json']);
    if (ex.code !== 0) err('baw execute 失败：' + (ex.errOut || ex.out).slice(0, 300));
    console.log('  执行结果：' + ex.out.slice(0, 500));
    console.log('  完成后查看：' + API + '/#/t/' + j.predicted);
    return;
  }
  if (sub === 'exec') {
    const i = argv.indexOf('--requestId');
    if (i < 0) err('用法：node 1meme-cli.mjs exec --requestId <id>');
    const ex = run('baw', ['contract-call', 'execute', '--requestId', argv[i + 1], '--json']);
    console.log('  执行结果：' + (ex.code === 0 ? ex.out.slice(0, 500) : '失败：' + (ex.errOut || ex.out).slice(0, 300)));
    return;
  }
  err('未知命令。用法：launch | exec | check | idea | info | skill');
}

main().catch((e) => err(String(e && e.message || e).slice(0, 300)));
