#!/usr/bin/env bash
# 前端一键部署（自动 bump 版本号 + 部署后自检）
# 用法: bash scripts/deploy-web.sh "本次改动说明"
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LP="$ROOT/launchpad"
SERVER="${SERVER:-root@47.82.71.152}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
NOTE="${1:-部署}"

# 1) 合约同步自检（不同步直接退出）
node "$ROOT/scripts/sync-contract.mjs" || exit 1

# 1.5) 合约测试（不变式 + 模块矩阵），失败则阻断部署
export PATH="$ROOT/.foundry/bin:$PATH"
if command -v forge >/dev/null 2>&1; then
  echo "①' 跑合约测试…"
  if ! (cd "$ROOT/contracts" && forge test --no-match-test "invariant" -q >/tmp/forge-test.log 2>&1); then
    echo "❌ 合约测试失败，禁止部署："
    tail -25 /tmp/forge-test.log
    exit 1
  fi
  if ! (cd "$ROOT/contracts" && forge test --match-test "invariant" -q >/tmp/forge-inv.log 2>&1); then
    echo "❌ 不变式测试失败（可能出现貔貅/增发/改税/账目不平），禁止部署："
    tail -25 /tmp/forge-inv.log
    exit 1
  fi
  echo "   ✅ 合约测试 + 不变式测试通过"
else
  echo "⚠️ 未找到 forge，跳过合约测试（建议安装：FOUNDRY_DIR=.foundry bash <(curl -L https://foundry.paradigm.xyz)）"
fi

# 2) 自动 bump 版本号
OLD=$(grep -o '?v=[0-9]*' "$LP/index.html" | head -1 | cut -d= -f2)
NEW=$((OLD + 1))
python3 - "$LP/index.html" "$NEW" <<'PY'
import re, sys
p, v = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8').read()
s = re.sub(r'\?v=\d+', '?v=' + v, s)
open(p, 'w', encoding='utf-8').write(s)
PY
echo "版本号 ?v=$OLD → ?v=$NEW"

# 2.5) 一致性审计（结构体/注册表/AI/残留），不一致禁止部署
node "$ROOT/scripts/audit-sync.mjs" || { echo "❌ 模块库与合约不一致，禁止部署"; exit 1; }

# 2.6) 注入模块数（__MODN__ -> 真实数量）
MODN=$(python3 -c "import json;print(len(json.load(open('$ROOT/shared/module-docs.json')).get('modules',[])))" 2>/dev/null || echo 300)
python3 -c "p='$LP/index.html';s=open(p,encoding='utf-8').read().replace('__MODN__','$MODN');open(p,'w',encoding='utf-8').write(s)"
echo "模块数注入: $MODN"

# 3) 语法检查
node --check "$LP/app.js" >/dev/null || { echo "❌ app.js 语法错误"; exit 1; }
node --check "$LP/i18n.js" >/dev/null || { echo "❌ i18n.js 语法错误"; exit 1; }

# 4) 打包
cd "$LP"
# CLI 单一来源：始终从 agent-cli/ 同步，避免线上 /cli.mjs 与源码漂移
cp -f "$ROOT/agent-cli/1meme-cli.mjs" "$LP/cli.mjs" 2>/dev/null || true
cp index.html app.js style.css i18n.js tokenCode.js modular.js dist/ 2>/dev/null || true
for f in docs.html docs-quickstart.html docs-contracts.html admin.html about.html modules.html agent.html; do
  [ -f "$f" ] && cp "$f" dist/ || true
done
cp -f mascot-*.svg favicon.svg dist/ 2>/dev/null || true
cp -f skill.md cli.mjs modules.json dist/ 2>/dev/null || true
rm -rf dist/abi && mkdir -p dist/abi && cp "$ROOT"/contracts/*abi*.json dist/abi/ 2>/dev/null || true
cd dist
tar czf /tmp/site-deploy.tgz --exclude='._*' index.html docs.html docs-quickstart.html docs-contracts.html about.html admin.html modules.html agent.html \
  app.js style.css ethers.js wc.js i18n.js tokenCode.js modular.js favicon.svg abi skill.md cli.mjs modules.json 2>/dev/null || \
tar czf /tmp/site-deploy.tgz index.html app.js style.css ethers.js wc.js i18n.js tokenCode.js modular.js favicon.svg modules.html about.html agent.html skill.md cli.mjs modules.json

# 5) 上传
scp -i "$KEY" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$ROOT/scripts/known_hosts" /tmp/site-deploy.tgz "$SERVER:/tmp/" >/dev/null
ssh -i "$KEY" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$ROOT/scripts/known_hosts" -T "$SERVER" \
  "tar xzf /tmp/site-deploy.tgz -C /var/www/one-meme && chown -R www-data:www-data /var/www/one-meme && systemctl reload nginx" >/dev/null

# 6) 部署后自检
sleep 2
LIVE=$(curl -s https://1meme.meme/ | grep -o '?v=[0-9]*' | head -1 | cut -d= -f2)
if [ "$LIVE" != "$NEW" ]; then echo "❌ 线上版本号 $LIVE ≠ 期望 $NEW"; exit 1; fi
echo "✅ 线上版本 v=$LIVE"

# 6.5) 自动更新 HANDOFF 状态区块（版本/工厂/部署器/模块数）
python3 - "$ROOT" "$NEW" <<'PY2'
import sys, re, json, os, datetime
root, ver = sys.argv[1], sys.argv[2]
h = os.path.join(root, 'launchpad/HANDOFF.md')
if not os.path.exists(h): sys.exit(0)
html = open(os.path.join(root, 'launchpad/index.html'), encoding='utf-8').read()
js = open(os.path.join(root, 'launchpad/app.js'), encoding='utf-8').read()
factory = (re.search(r'NOVA_FACTORY="(0x[0-9a-fA-F]{40})"', html) or [None, '?'])[1]
deployer = (re.search(r'deployer:\s*"(0x[0-9a-fA-F]{40})"', js) or [None, '?'])[1]
live = 0
try:
    reg = json.load(open(os.path.join(root, 'shared/modules.json'), encoding='utf-8'))
    live = sum(1 for m in reg['modules'] if m['status'] == 'live')
except Exception:
    pass
now = datetime.datetime.now().strftime('%Y-%m-%d %H:%M')
block = (
 '<!-- AUTO:STATE 由 scripts/deploy-web.sh 自动生成，请勿手改 -->\n'
 f'**当前状态（{now} 自动更新）**\n'
 f'- 线上：https://1meme.meme （**v={ver}**）\n'
 f'- 工厂：`{factory}`\n'
 f'- 部署器：`{deployer}`\n'
 f'- 已实现模块：**{live} 个**（详见 shared/modules.json）\n'
 '<!-- /AUTO:STATE -->'
)
s = open(h, encoding='utf-8').read()
s2 = re.sub(r'<!-- AUTO:STATE.*?<!-- /AUTO:STATE -->', block, s, flags=re.S)
if s2 != s:
    open(h, 'w', encoding='utf-8').write(s2)
    print("📌 HANDOFF 状态区块已更新")
PY2

# 7) 写变更日志
python3 - "$ROOT/launchpad/HANDOFF.md" "$NEW" "$NOTE" <<'PY'
import sys, datetime, re, os
p, v, note = sys.argv[1], sys.argv[2], sys.argv[3]
if not os.path.exists(p): sys.exit(0)
s = open(p, encoding='utf-8').read()
line = "- %s | 前端 | %s | v=%s\n" % (datetime.datetime.now().strftime('%Y-%m-%d %H:%M'), note, v)
if '## 十八、变更日志' in s:
    s = s.replace('## 十八、变更日志（按时间倒序，自动追加）\n', '## 十八、变更日志（按时间倒序，自动追加）\n\n' + line, 1)
else:
    s += '\n\n## 十八、变更日志\n\n' + line
open(p, 'w', encoding='utf-8').write(s)
print("📝 已写入变更日志")
PY
echo "🎉 部署完成：$NOTE"
