#!/usr/bin/env python3
# 为 308 个模块批量生成对抗性测试 + gas 探针（生成到 contracts/test/generated/）
# 每个模块生成：
#   ① 权限对抗：非 token 地址调用每个 onlyToken 钩子 → 必须 revert
#   ② 重复初始化：代理已初始化后再次 init → 必须 revert
#   ③ 边界冒烟：默认合法参数 + 时间 warp 到 2026-11-22，钩子必须成功；极端参数部署可拒绝、部署成功则钩子不得异常
#   ④ gas 探针：console.log 输出 GASPROBE|<id>|<hook>|<gas>，供 scripts/collect-module-gas.py 收集
# 说明：重入类对抗（恶意中奖合约回调双领）需按模块中奖语义定制，本生成器不覆盖。
import re, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTRACTS = os.path.join(ROOT, 'contracts')
KIT = os.path.join(CONTRACTS, 'kit')
TEST = os.path.join(CONTRACTS, 'test')
GEN = os.path.join(TEST, 'generated')
os.makedirs(GEN, exist_ok=True)

build = open(os.path.join(ROOT, 'scripts', 'build-v2.mjs'), encoding='utf-8').read()
pat = re.compile(r"\{\s*id:\s*'([^']+)',\s*file:\s*'([^']+)',\s*contract:\s*'([^']+)',\s*name:\s*'([^']*)',\s*initData:\s*'([^']*)'\s*\}")
items = pat.findall(build)
print('注册模块:', len(items))

FUNC_RE = re.compile(r"function\s+(\w+)\s*\(([^)]*)\)\s+external\s+(payable\s+)?(override\s+)?([a-zA-Z0-9_]+\s+)?\{")


def param_types(args_str):
    out = []
    for a in args_str.split(','):
        a = a.strip()
        if not a:
            continue
        a = a.split(' memory ')[-1].split(' calldata ')[-1].strip()
        if not a.startswith('address payable'):
            parts = a.split(' ')
            if len(parts) > 1:
                a = ' '.join(parts[:-1])
        out.append(a)
    return out


def enc(name, ptypes, vals):
    return 'abi.encodeWithSignature("%s(%s)", %s)' % (name, ','.join(ptypes), ', '.join(vals))


N = 0
for (mid, fname, cname, cname_zh, initData) in items:
    path = os.path.join(KIT, fname)
    if not os.path.exists(path):
        print('  [skip missing]', fname)
        continue
    src = open(path, encoding='utf-8').read()
    funcs = []
    for m in FUNC_RE.finditer(src):
        funcs.append({
            'name': m.group(1),
            'ptypes': param_types(m.group(2)),
            'payable': bool(m.group(3)),
            'mod': (m.group(5) or '').strip(),
        })
    only_token_hooks = [f for f in funcs if f['name'] in ('onBuy', 'onSell', 'onTax', 'onGraduated') and f['mod'] == 'onlyToken']
    hooks_all = [f for f in funcs if f['name'] in ('onBuy', 'onSell', 'onTax', 'onGraduated')]

    if initData == '':
        DEFAULT = 'hex""'
    elif initData == 'uint256':
        DEFAULT = 'abi.encode(uint256(1))'
    elif initData == 'address':
        DEFAULT = 'abi.encode(alice)'
    elif initData == '(address,uint256)':
        DEFAULT = 'abi.encode(alice, uint256(1))'
    elif initData == '(uint256,uint256)':
        DEFAULT = 'abi.encode(uint256(1), uint256(1))'
    elif initData == '(uint256,uint256,uint256)':
        DEFAULT = 'abi.encode(uint256(1), uint256(1), uint256(1))'
    elif initData == '(uint256,uint256,uint256,uint256)':
        DEFAULT = 'abi.encode(uint256(1), uint256(1), uint256(1), uint256(1))'
    else:
        DEFAULT = 'hex""'

    L = ['// SPDX-License-Identifier: MIT',
         'pragma solidity 0.8.24;',
         'import {Test} from "forge-std/Test.sol";',
         'import {console} from "forge-std/console.sol";',
         'import {ModProxy} from "../../kit/ModProxy.sol";',
         'import {%s} from "../../kit/%s";' % (cname, fname),
         '',
         '/// 对抗性测试（自动生成）：%s (%s)' % (cname_zh, mid),
         'contract Gen%sTest is Test {' % cname,
         '    address token = address(0x700E1);',
         '    address attacker = address(0xBEEF);',
         '    address alice = address(0xA11CE);',
         '    bytes DATA = %s;' % DEFAULT,
         '',
         '    function setUp() public { vm.deal(token, 10 ether); vm.deal(address(this), 10 ether); vm.warp(1795305600); }   // 2026-11-22',
         '',
         '    function proxy(bytes memory data) internal returns (address) {',
         '        return address(new ModProxy(address(new %s()), token, data));' % cname,
         '    }',
         '']

    # ① 权限对抗
    for f in only_token_hooks:
        n = f['name']
        pt = list(f['ptypes'])
        if n in ('onBuy', 'onSell'):
            vals = ['alice', '100 ether', '1 ether']
        elif n == 'onTax':
            vals = ['1 ether']
            pt = ['uint256']
        else:
            vals = ['address(0)', '0']
        v = '{value: 1 ether}' if (f['payable'] and n == 'onTax') else ('{value: 1 wei}' if f['payable'] else '')
        calld = enc(n, pt, vals)
        L += ['    function test_%s_rejectsNonToken() public {' % n,
              '        address m = proxy(DATA);',
              '        vm.prank(attacker);',
              '        vm.expectRevert();',
              '        (bool ok,) = m.call%s(%s); ok;' % (v, calld),
              '    }',
              '']

    # ② 重复初始化
    L += ['    function test_init_replayReverts() public {',
          '        address m = proxy(DATA);',
          '        vm.prank(token);',
          '        vm.expectRevert();',
          '        (bool ok,) = m.call(abi.encodeWithSignature("init(address,bytes)", token, DATA)); ok;',
          '    }',
          '']

    # ③ 边界冒烟
    extremes = ['DATA']
    if initData == 'uint256':
        extremes += ['abi.encode(uint256(0))', 'abi.encode(type(uint256).max)']
    elif initData == 'address':
        extremes += ['abi.encode(address(0))', 'abi.encode(address(this))']
    elif initData == '(address,uint256)':
        extremes += ['abi.encode(address(0), uint256(0))', 'abi.encode(address(this), uint256(1))']
    elif initData == '(uint256,uint256)':
        extremes += ['abi.encode(uint256(0), uint256(0))', 'abi.encode(type(uint256).max, type(uint256).max)']
    elif initData == '(uint256,uint256,uint256)':
        extremes += ['abi.encode(uint256(0), uint256(0), uint256(0))', 'abi.encode(type(uint256).max, type(uint256).max, type(uint256).max)']
    elif initData == '(uint256,uint256,uint256,uint256)':
        extremes += ['abi.encode(uint256(0), uint256(0), uint256(0), uint256(0))', 'abi.encode(type(uint256).max, type(uint256).max, type(uint256).max, type(uint256).max)']

    for i, e in enumerate(extremes):
        strict = (i == 0)
        L += ['    function test_boundary_init_%d_hooksOK() public {' % i,
              '        bytes memory data = %s;' % e,
              '        address m;',
              '        try this.tryProxy(data) returns (address pm) { m = pm; }',
              '        catch { return; }   // 拒绝非法参数也视为通过（有明确 revert 即可）',
              '']
        for f in hooks_all:
            n = f['name']
            pt = list(f['ptypes'])
            if n in ('onBuy', 'onSell'):
                vals = ['alice', '100 ether', '1 ether']
            elif n == 'onTax':
                vals = ['1 ether']
                pt = ['uint256']
            else:
                vals = ['address(0)', '0']
            v = '{value: 1 ether}' if (f['payable'] and n == 'onTax') else ('{value: 1 wei}' if f['payable'] else '')
            calld = enc(n, pt, vals)
            L += ['        vm.prank(token);',
                  '        (bool ok%s%d,) = m.call%s(%s);' % (n, i, v, calld)]
            if strict:
                L += ['        assertTrue(ok%s%d, "%s must not revert with data=%s");' % (n, i, n, '')]
            else:
                L += ['        if (!ok%s%d) return;   // 极端参数下的 revert 视为参数校验' % (n, i)]
        L += ['    }', '']

    # ④ gas 探针
    L += ['    function test_gasProbe() public {',
          '        address m = proxy(DATA);',
          '        vm.prank(token); (bool w0,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); w0;',
          '        vm.prank(token); (bool w1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether)); w1;',
          '        vm.prank(token); (bool w2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether)); w2;',
          '        vm.prank(token); (bool w3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); w3;',
          '        uint256 g0 = gasleft(); vm.prank(token); (bool a0,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); a0;',
          '        console.log(string.concat("GASPROBE|", "%s", "|onTax|", vm.toString(g0 - gasleft())));' % mid,
          '        uint256 g1 = gasleft(); vm.prank(token); (bool a1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100 ether, 1 ether)); a1;',
          '        console.log(string.concat("GASPROBE|", "%s", "|onBuy|", vm.toString(g1 - gasleft())));' % mid,
          '        uint256 g2 = gasleft(); vm.prank(token); (bool a2,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", alice, 100 ether, 1 ether)); a2;',
          '        console.log(string.concat("GASPROBE|", "%s", "|onSell|", vm.toString(g2 - gasleft())));' % mid,
          '        uint256 g3 = gasleft(); vm.prank(token); (bool a3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); a3;',
          '        console.log(string.concat("GASPROBE|", "%s", "|onGraduated|", vm.toString(g3 - gasleft())));' % mid,
          '    }',
          '',
          '    function tryProxy(bytes memory data) external returns (address) {',
          '        return proxy(data);',
          '    }',
          '}',
          '']

    outfile = os.path.join(GEN, 'Gen_%s.t.sol' % cname)
    open(outfile, 'w', encoding='utf-8').write('\n'.join(L))
    N += 1

print('生成测试文件:', N)
