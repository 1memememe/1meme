// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IFactoryV20 {
    function isImpl(address impl) external view returns (bool);
    function createModule(address impl, bytes calldata initData) external returns (address proxy);
}

struct ModReq {
    address impl;      // 已登记的模块实现
    bytes initData;    // 该币的模块参数（如抽奖频率、慈善地址）
}


import {IModule} from "./IModule.sol";

interface IRouterK {
    function addLiquidityETH(address token, uint256 amountTokenDesired, uint256 amountTokenMin,
        uint256 amountETHMin, address to, uint256 deadline) external payable
        returns (uint256 amountToken, uint256 amountETH, uint256 liquidity);
}

interface IUniswapV2PairK {
    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata data) external;
    function getReserves() external view returns (uint112, uint112, uint32);
    function token0() external view returns (address);
}

/// 内核：所有红线与规则写死在这里。子类只能挂模块，不能改规则。
abstract contract KernelV2 {
    // ---------- 红线（不可变） ----------
    uint256 public constant TOTAL = 1_000_000_000e18;
    uint256 public constant SALE = 800_000_000e18;
    uint256 public constant VIRTUAL_QUOTE = 5 ether;
    uint256 public constant FEE_BPS = 100;             // 平台费 1%
    uint256 public constant MAX_TAX_BPS = 1000;        // 税率上限 10%
    uint256 public constant MAX_TRANSFER_TAX_BPS = 1000;
    uint256 public constant CREATOR_CAP = TOTAL * 5 / 100;
    uint256 public constant MODULE_GAS = 5000000;  // 审计 C1：100 个冷地址逐个转账 ≈3.7M gas，5M 才够
    address public constant DEAD = address(0xdEaD);
    // ---- V2.1 毕业后永续（蝴蝶模式）----
    uint256 public constant POST_FEE_BPS = 30;        // 毕业后税币协议费 0.3%（蝴蝶同款）
    uint256 public constant LIQ_MIN = 50_000e18;      // 清算阈值下限 5 万枚
    uint256 public constant LIQ_MAX = 400_000e18;     // 清算阈值上限 40 万枚
    uint256 public constant LIQ_INIT = 200_000e18;    // 初始阈值 20 万枚（总量 0.02%）


    struct P {
        uint16 buyTaxBps;
        uint16 sellTaxBps;
        uint16 transferTaxBps;
        uint16 decayDays;
        uint16 progTaxEndBps;
        uint16 holdDays;
        uint16 holdDiscountBps;
        uint16 maxTxBps;
        uint16 maxWalletBps;
        uint16 snipeBlocks;
        uint256 snipeMaxWei;
        uint16 referralBps;
        uint16 moduleBps;
        uint16 cliffDays;
        uint16 vestDays;
        uint16 vestBps;      // 创建者首买进入释放的比例（10000=全锁）
        uint64 whitelistUntil;
        uint256 gradTarget;
        address[] recips;
        uint16[] shares;
        // ---- v2 追加 ----
        uint16[] moduleShares;   // 各模块分税份额（合计 10000）；空则均分
        uint16 lpBps;            // 税收加池比例
        uint16 burnBps;          // 每笔买入销毁代币比例（≤1000）
        uint16 rampDays;         // 限额渐进天数
        uint16 rampStartBps;     // 起始单笔上限
        address nftGate;         // NFT 门控地址（0=关闭）
        uint256 burnAtQuote;     // 里程碑销毁：募集达到该值触发
        uint16 burnAtBps;        // 里程碑销毁比例（占合约代币余额）
    }

    string public name;
    string public symbol;
    string public meta;               // JSON：{img,desc,x,tg,web}（与 V18 一致，详情页直接可用）
    address public immutable factory; // 部署它的工厂（前端据此判断 V18/V19）
    uint8 public constant decimals = 18;
    uint256 public totalSupply = TOTAL;

    address public immutable creator;
    address public immutable platform;
    address public immutable router;

    uint16 public immutable buyTaxBps;
    uint16 public immutable sellTaxBps;
    uint16 public immutable transferTaxBps;
    uint16 public immutable decayDays;
    uint16 public immutable progTaxEndBps;
    uint16 public immutable holdDays;
    uint16 public immutable holdDiscountBps;
    uint16 public immutable maxTxBps;
    uint16 public immutable maxWalletBps;
    uint16 public immutable snipeBlocks;
    uint256 public immutable snipeMaxWei;
    uint16 public immutable referralBps;
    uint16 public immutable moduleBps;
    uint16 public immutable cliffDays;
    uint16 public immutable vestDays;
    uint16 public immutable vestBps;
    uint64 public immutable whitelistUntil;
    uint256 public immutable gradTarget;
    uint16 public immutable lpBps;
    uint16 public immutable burnBps;
    uint16 public immutable rampDays;
    uint16 public immutable rampStartBps;
    address public immutable nftGate;
    uint256 public immutable burnAtQuote;
    uint16 public immutable burnAtBps;
    bool public milestoneBurned;
    uint16[] public moduleShares;
    uint256 public immutable createdAt;
    uint256 public immutable deployBlock;

    address[] public recips;
    uint16[] public shares;
    address[] public modules;

    address public referrerOf;
    mapping(address => address) public referrer;
    mapping(address => uint64) public firstBuyAt;
    mapping(address => bool) public whitelisted;
    mapping(address => uint256) public creatorBought;

    // 团队释放
    uint256 public vestTotal;
    uint256 public vestClaimed;
    uint256 public vestStart;

    uint256 public realQuote;
    uint256 public sold;
    uint256 public lpReserve;
    bool public graduated;

    // ---- V2.1 毕业后永续状态 ----
    address public mainPair;         // 毕业后主池（毕业时惰性解析缓存）
    uint256 public liqThreshold;     // 动态清算阈值（LIQ_MIN~LIQ_MAX 自调）
    uint256 public totalLiquidated;  // 已清算分发的 BNB 累计
    bool internal inLiquidate;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Bought(address indexed buyer, uint256 tokensOut, uint256 paid);
    event Sold(address indexed seller, uint256 tokensIn, uint256 received);
    event Graduated(address pair, uint256 liquidity);
    event ModuleFailed(uint256 index, bytes4 sel);
    event ReferralPaid(address ref, uint256 amount);

    constructor(string memory n, string memory s, string memory mt, address cr, address pf, address rt, P memory p, ModReq[] memory reqs) {
        require(p.buyTaxBps <= MAX_TAX_BPS && p.sellTaxBps <= MAX_TAX_BPS, "tax");
        require(p.transferTaxBps <= MAX_TRANSFER_TAX_BPS, "ttax");
        require(p.referralBps <= 500 && p.moduleBps <= 10000, "split");   // 允许 100% 全给模块（如全分红）
        require(reqs.length <= 4, "modules");
        name = n; symbol = s; meta = mt; factory = msg.sender;
        creator = cr; platform = pf;
        router = rt == address(0) ? 0x10ED43C718714eb63d5aA57B78B54704E256024E : rt;
        buyTaxBps = p.buyTaxBps; sellTaxBps = p.sellTaxBps; transferTaxBps = p.transferTaxBps;
        decayDays = p.decayDays; progTaxEndBps = p.progTaxEndBps;
        holdDays = p.holdDays; holdDiscountBps = p.holdDiscountBps;
        maxTxBps = p.maxTxBps; maxWalletBps = p.maxWalletBps;
        snipeBlocks = p.snipeBlocks; snipeMaxWei = p.snipeMaxWei;
        referralBps = p.referralBps; moduleBps = p.moduleBps;
        cliffDays = p.cliffDays; vestDays = p.vestDays; vestBps = p.vestBps > 10000 ? 10000 : p.vestBps;
        whitelistUntil = p.whitelistUntil;
        gradTarget = p.gradTarget == 0 ? 15 ether : p.gradTarget;
        lpBps = p.lpBps > 5000 ? 5000 : p.lpBps;
        burnBps = p.burnBps > 1000 ? 1000 : p.burnBps;
        rampDays = p.rampDays;
        rampStartBps = p.rampStartBps > 10000 ? 10000 : p.rampStartBps;
        nftGate = p.nftGate;
        burnAtQuote = p.burnAtQuote;
        burnAtBps = p.burnAtBps > 5000 ? 5000 : p.burnAtBps;
        for (uint256 i = 0; i < p.moduleShares.length; i++) moduleShares.push(p.moduleShares[i]);
        createdAt = block.timestamp; deployBlock = block.number;

        uint256 sum;
        for (uint256 i = 0; i < p.recips.length; i++) { recips.push(p.recips[i]); shares.push(p.shares[i]); sum += p.shares[i]; }
        require(p.recips.length == 0 || sum == 10000, "shares");

        // 模块 = (实现, 参数)：实现必须已登记，代理由工厂为这个代币创建（状态按币隔离）
        for (uint256 i = 0; i < reqs.length; i++) {
            require(IFactoryV20(msg.sender).isImpl(reqs[i].impl), "module");
            modules.push(IFactoryV20(msg.sender).createModule(reqs[i].impl, reqs[i].initData));
        }
        balanceOf[address(this)] = TOTAL;
        emit Transfer(address(0), address(this), TOTAL);
    }

    // ---------- ERC20 ----------
    function transfer(address to, uint256 v) external returns (bool) { _move(msg.sender, to, v); return true; }
    function approve(address sp, uint256 v) external returns (bool) {
        allowance[msg.sender][sp] = v; emit Approval(msg.sender, sp, v); return true;
    }
    function transferFrom(address f, address t, uint256 v) external returns (bool) {
        uint256 a = allowance[f][msg.sender];
        require(a >= v, "allow");
        if (a != type(uint256).max) allowance[f][msg.sender] = a - v;
        _move(f, t, v);
        return true;
    }

    function _move(address f, address t, uint256 v) internal {
        require(balanceOf[f] >= v, "bal");
        uint256 tax = (transferTaxBps > 0 && f != address(this) && t != address(this) && t != DEAD)
            ? v * transferTaxBps / 10000 : 0;
        uint256 net = v - tax;
        balanceOf[f] -= v;
        balanceOf[t] += net;
        if (tax > 0) {
            if (graduated) {
                balanceOf[address(this)] += tax;   // V2.1：毕业后税代币累积，等清算换 BNB
            } else {
                balanceOf[DEAD] += tax;
                emit Transfer(f, DEAD, tax);
            }
        }
        emit Transfer(f, t, net);
        _hookTransfer(f, t, net);
    }

    // ---------- 税率 ----------
    /// 与 V18 同名同义：每枚代币价格（wei）
    function price() public view returns (uint256) {
        uint256 left = SALE - sold;
        return (VIRTUAL_QUOTE + realQuote) * 1e18 / (left + 1);
    }

    /// 本内核只支持 BNB 计价，返回 0 与 V18 的 quote()==address(0) 语义一致
    function quote() external pure returns (address) { return address(0); }

    function currentTax(bool isBuy, address who) public view returns (uint256) {
        uint256 base = isBuy ? buyTaxBps : sellTaxBps;
        if (base == 0) return 0;
        if (decayDays > 0) {
            uint256 daysElapsed = (block.timestamp - createdAt) / 1 days;
            if (daysElapsed >= decayDays) return 0;
            base = base * (decayDays - daysElapsed) / decayDays;
        }
        if (progTaxEndBps > 0) {
            uint256 prog = realQuote * 10000 / gradTarget;
            if (prog > 10000) prog = 10000;
            base = (base * (10000 - prog) + uint256(progTaxEndBps) * prog) / 10000;
        }
        if (!isBuy && holdDays > 0 && who != address(0)) {
            uint64 since = firstBuyAt[who];
            if (since > 0 && block.timestamp >= uint256(since) + uint256(holdDays) * 1 days) {
                base = base * (10000 - holdDiscountBps) / 10000;
            }
        }
        return base;
    }

    // ---------- 曲线 ----------
    function quoteBuy(uint256 qIn) public view returns (uint256) {
        uint256 net = qIn * (10000 - FEE_BPS) / 10000;
        uint256 x = VIRTUAL_QUOTE + realQuote;
        uint256 y = SALE - sold;
        return y - (x * y) / (x + net);
    }

    function buy(uint256 minOut) external payable returns (uint256) { return _buy(minOut, address(0)); }
    function buyWithRef(uint256 minOut, address ref) external payable returns (uint256) { return _buy(minOut, ref); }

    function _buy(uint256 minOut, address ref) internal returns (uint256 out) {
        require(!graduated, "grad");
        require(msg.value > 0, "zero");
        _gate(msg.sender);

        uint256 taxBps = currentTax(true, msg.sender);
        uint256 tax = msg.value * taxBps / 10000;
        uint256 fee = msg.value * FEE_BPS / 10000;
        uint256 net = msg.value - tax - fee;

        uint256 x = VIRTUAL_QUOTE + realQuote;
        uint256 y = SALE - sold;
        out = y - (x * y) / (x + net);
        require(out >= minOut, "slip");

        uint256 capBps = currentMaxTxBps();
        if (capBps > 0) require(out <= SALE * capBps / 10000, "max tx");
        if (maxWalletBps > 0) require(balanceOf[msg.sender] + out <= TOTAL * maxWalletBps / 10000, "max wallet");
        if (snipeBlocks > 0 && block.number < deployBlock + snipeBlocks && snipeMaxWei > 0) {
            require(msg.value <= snipeMaxWei, "snipe");
        }

        // 设计局限：只能限制创建者地址本身；创建者用小号买无法在链上识别。
        // 这是"减速带"而非"绝对保证"，页面会展示 creatorBought 供用户核查。
        if (msg.sender == creator) {
            creatorBought[creator] += out;
            require(creatorBought[creator] <= CREATOR_CAP, "creator cap");
        }
        if (firstBuyAt[msg.sender] == 0) firstBuyAt[msg.sender] = uint64(block.timestamp);
        if (ref != address(0) && ref != msg.sender) referrer[msg.sender] = ref;

        // 交易销毁：按买入量的 burnBps 打进黑洞（≤10%）
        uint256 burn = out * burnBps / 10000;
        uint256 toBuyer = out - burn;

        balanceOf[address(this)] -= out;
        balanceOf[msg.sender] += toBuyer;
        if (burn > 0) {
            balanceOf[DEAD] += burn;
            emit Transfer(address(this), DEAD, burn);
        }
        sold += out;
        realQuote += net;

        emit Transfer(address(this), msg.sender, toBuyer);
        emit Bought(msg.sender, toBuyer, msg.value);

        _hookBuy(msg.sender, toBuyer, tax);
        _distributeTax(tax, msg.sender);
        _payPlatform(fee);
        _checkMilestoneBurn();
        _afterTrade();
    }

    function sell(uint256 tokensIn, uint256 minOut) external returns (uint256 out) {
        require(!graduated, "grad");
        require(tokensIn > 0 && balanceOf[msg.sender] >= tokensIn, "bal");
        uint256 x = VIRTUAL_QUOTE + realQuote;
        uint256 y = SALE - sold;
        out = x - (x * y) / (y + tokensIn);
        if (out > realQuote) out = realQuote;

        uint256 tax = out * currentTax(false, msg.sender) / 10000;
        uint256 fee = out * FEE_BPS / 10000;
        uint256 net = out - tax - fee;
        require(net >= minOut, "slip");

        balanceOf[msg.sender] -= tokensIn;
        balanceOf[address(this)] += tokensIn;
        sold -= tokensIn;
        realQuote -= out;

        emit Transfer(msg.sender, address(this), tokensIn);
        emit Sold(msg.sender, tokensIn, net);

        _hookSell(msg.sender, tokensIn, tax);
        _distributeTax(tax, msg.sender);
        _payPlatform(fee);
        (bool ok,) = msg.sender.call{value: net}("");
        require(ok, "pay");
        _afterTrade();
    }

    /// 创建者首买（受 5% 上限约束，进入释放计划）
    function creatorBuy(uint256 minOut) external payable returns (uint256 out) {
        require(msg.sender == creator, "auth");
        out = _buy(minOut, address(0));
        // 按 vestBps 比例转入释放计划（默认全锁）
        if (vestDays > 0 && vestBps > 0) {
            uint256 amount = out * vestBps / 10000;
            if (amount > 0) {
                balanceOf[creator] -= amount;
                balanceOf[address(this)] += amount;
                vestTotal += amount;
                if (vestStart == 0) vestStart = block.timestamp;
                emit Transfer(creator, address(this), amount);
            }
        }
    }

    function claimVested() external returns (uint256 amount) {
        require(msg.sender == creator, "auth");
        require(vestDays > 0 && vestTotal > 0, "no vest");
        uint256 start = vestStart + uint256(cliffDays) * 1 days;
        if (block.timestamp < start) return 0;
        uint256 elapsed = block.timestamp - start;
        uint256 span = uint256(vestDays) * 1 days;
        uint256 unlocked = elapsed >= span ? vestTotal : vestTotal * elapsed / span;
        amount = unlocked - vestClaimed;
        if (amount == 0) return 0;
        vestClaimed += amount;
        balanceOf[address(this)] -= amount;
        balanceOf[creator] += amount;
        emit Transfer(address(this), creator, amount);
    }

    /// NFT 门控（0x0 = 关闭）：要求持有人至少 1 枚 NFT
    function _nftOk(address who) internal view returns (bool) {
        if (nftGate == address(0)) return true;
        (bool ok, bytes memory ret) = nftGate.staticcall(
            abi.encodeWithSignature("balanceOf(address)", who)
        );
        if (!ok || ret.length < 32) return false;
        return abi.decode(ret, (uint256)) > 0;
    }

    /// 当前生效的单笔上限（bps）：rampDays 内从 rampStartBps 线性升到 maxTxBps
    function currentMaxTxBps() public view returns (uint256) {
        if (maxTxBps == 0) return 0;
        if (rampDays == 0 || rampStartBps == 0 || rampStartBps >= maxTxBps) return maxTxBps;
        uint256 elapsed = block.timestamp - createdAt;
        uint256 span = uint256(rampDays) * 1 days;
        if (elapsed >= span) return maxTxBps;
        return rampStartBps + (maxTxBps - rampStartBps) * elapsed / span;
    }

    function _gate(address buyer) internal view {
        if (whitelistUntil > 0 && block.timestamp < whitelistUntil) {
            require(whitelisted[buyer], "not whitelisted");
        }
        if (nftGate != address(0)) require(_nftOk(buyer), "nft gate");
    }

    function setWhitelist(address[] calldata who, bool allow) external {
        require(msg.sender == creator, "auth");
        require(whitelistUntil > 0 && block.timestamp < whitelistUntil, "whitelist closed");
        for (uint256 i = 0; i < who.length; i++) whitelisted[who[i]] = allow;
    }

    // ---------- 税收分配 ----------
    /// 里程碑销毁：募集额达到阈值后，把合约里的一部分代币打进黑洞（只触发一次）
    function _checkMilestoneBurn() internal {
        if (milestoneBurned || burnAtBps == 0 || burnAtQuote == 0) return;
        if (realQuote < burnAtQuote) return;
        milestoneBurned = true;
        uint256 bal = balanceOf[address(this)];
        uint256 burn = bal * burnAtBps / 10000;
        if (burn == 0) return;
        balanceOf[address(this)] -= burn;
        balanceOf[DEAD] += burn;
        emit Transfer(address(this), DEAD, burn);
    }

    function _distributeTax(uint256 tax, address who) internal {
        if (tax == 0) return;
        // 推荐返佣
        uint256 rf = tax * referralBps / 10000;
        address ref = referrer[who];
        if (rf > 0 && ref != address(0)) { _payTo(ref, rf); emit ReferralPaid(ref, rf); tax -= rf; }

        // 税收加池
        if (lpBps > 0) {
            uint256 lpAmt = tax * lpBps / 10000;
            if (lpAmt > 0) { lpReserve += lpAmt; tax -= lpAmt; }
        }

        // 模块：按 moduleShares 分配，未配置则均分
        uint256 m = tax * moduleBps / 10000;
        uint256 used = 0;
        if (m > 0 && modules.length > 0) {
            bytes4 sel = bytes4(keccak256("onTax(uint256)"));
            bool proportional = moduleShares.length == modules.length;
            uint256 shareSum = 0;
            if (proportional) {
                for (uint256 i = 0; i < moduleShares.length; i++) shareSum += moduleShares[i];
                if (shareSum == 0) proportional = false;
            }
            for (uint256 i = 0; i < modules.length; i++) {
                uint256 amt;
                if (proportional) {
                    amt = (i == modules.length - 1) ? (m - used) : m * moduleShares[i] / shareSum;
                } else {
                    amt = m / modules.length;
                }
                if (amt == 0) continue;
                used += amt;
                _callModule(i, abi.encodeWithSignature("onTax(uint256)", amt), amt, sel);
            }
        }
        uint256 rest = tax - used;

        // 多接收人
        if (recips.length > 0 && rest > 0) {
            uint256 left = rest;
            for (uint256 i = 0; i < recips.length; i++) {
                uint256 part = (i == recips.length - 1) ? left : rest * shares[i] / 10000;
                if (part > left) part = left;
                left -= part;
                if (part > 0) _payTo(recips[i], part);
            }
        } else if (rest > 0) {
            _payTo(platform, rest);
        }
    }

    function _payTo(address to, uint256 amt) internal {
        (bool ok,) = to.call{value: amt}("");
        if (!ok) lpReserve += amt;
    }

    function _payPlatform(uint256 fee) internal {
        if (fee == 0) return;
        (bool ok,) = platform.call{value: fee}("");
        if (!ok) lpReserve += fee;
    }

    // ---------- 钩子 ----------
    // 第三参传「买入毛额 msg.value」而非税：模块的金额门槛/返佣/尾数玩法都按买家实际付出计价
    // （税会随税率/衰减变化，传税会让 1% 返佣实际只有 0.02%——2026-11-07 链上实测发现）
    function _hookBuy(address buyer, uint256 out, uint256) internal {
        _broadcast(abi.encodeWithSignature("onBuy(address,uint256,uint256)", buyer, out, msg.value), 0,
            bytes4(keccak256("onBuy(address,uint256,uint256)")));
    }
    function _hookSell(address seller, uint256 amount, uint256 tax) internal {
        _broadcast(abi.encodeWithSignature("onSell(address,uint256,uint256)", seller, amount, tax), 0,
            bytes4(keccak256("onSell(address,uint256,uint256)")));
    }
    function _hookTransfer(address f, address t, uint256 v) internal {
        if (modules.length == 0) return;
        if (graduated && mainPair != address(0) && (f == mainPair || t == mainPair)) {
            // V2.1：毕业后主池交易 → 合成 onBuy/onSell（第三参=转账代币数量，金额玩法按转账量判定永续）
            if (f == mainPair) {
                _broadcast(abi.encodeWithSignature("onBuy(address,uint256,uint256)", t, v, v), 0,
                    bytes4(keccak256("onBuy(address,uint256,uint256)")));
            } else {
                _broadcast(abi.encodeWithSignature("onSell(address,uint256,uint256)", f, v, v), 0,
                    bytes4(keccak256("onSell(address,uint256,uint256)")));
            }
        } else {
            _broadcast(abi.encodeWithSignature("onTransfer(address,address,uint256)", f, t, v), 0,
                bytes4(keccak256("onTransfer(address,address,uint256)")));
        }
    }

    function _broadcast(bytes memory data, uint256 value, bytes4 sel) internal {
        for (uint256 i = 0; i < modules.length; i++) _callModule(i, data, value, sel);
    }

    function _callModule(uint256 i, bytes memory data, uint256 value, bytes4 sel) internal {
        address m = modules[i];
        if (m == address(0)) return;
        (bool ok,) = m.call{value: value, gas: MODULE_GAS}(data);
        if (!ok) emit ModuleFailed(i, sel);
    }

    // ---------- 毕业 ----------
    function _afterTrade() internal { if (!graduated && realQuote >= gradTarget) _graduate(); }

    function _graduate() internal {
        uint256 tokensForLp = balanceOf[address(this)];
        uint256 liq = address(this).balance;   // 毕业时把合约里所有 BNB 都注入池子，避免资金滞留
        allowance[address(this)][router] = tokensForLp;
        (bool ok,) = router.call{value: liq}(
            abi.encodeWithSignature("addLiquidityETH(address,uint256,uint256,uint256,address,uint256)",
                address(this), tokensForLp, 0, 0, DEAD, block.timestamp + 600)
        );
        // 不能静默吞掉失败：毕业交易必须成功，否则 gas 估算会低估
        //（EIP-150 下子调用需要 >63/64 预算，估算器只有在失败会 revert 时才能算对）
        require(ok, "grad failed");
        graduated = true;
        liqThreshold = LIQ_INIT;
        _mainPair();   // 毕业时 pair 已由 router 创建，缓存主池
        emit Graduated(address(0), liq);
        _broadcast(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), liq), 0,
            bytes4(keccak256("onGraduated(address,uint256)")));
    }

    // ---------- V2.1 毕业后清算（蝴蝶模式）----------
    /// 任何人可调：累积税代币达阈值 → 主池换成 BNB → 扣 0.3% 平台费 → 其余走税分配管线
    function liquidate() external returns (uint256 bnbDistributed) {
        require(graduated, "not graduated");
        require(!inLiquidate, "reentry");
        uint256 amountIn = balanceOf[address(this)];
        if (amountIn == 0 || amountIn < liqThreshold) return 0;
        address pair = _mainPair();
        if (pair == address(0)) return 0;
        inLiquidate = true;

        (uint256 rIn, uint256 rOut, bool isTok0) = _reserves(pair);
        if (rIn == 0 || rOut == 0) { inLiquidate = false; return 0; }

        uint256 out = _amountOut(amountIn, rIn, rOut);
        // 滑点保护：清算后价格 < 清算前 90% → 只卖一半 + 降阈值；否则升阈值
        uint256 priceBefore = rOut * 1e18 / rIn;
        uint256 priceAfter = (rOut - out) * 1e18 / (rIn + amountIn);
        if (priceAfter < priceBefore * 90 / 100) {
            amountIn /= 2;
            out = _amountOut(amountIn, rIn, rOut);
            uint256 nxt = liqThreshold * 7 / 10;
            liqThreshold = nxt < LIQ_MIN ? LIQ_MIN : nxt;
        } else {
            uint256 nxt = liqThreshold * 13 / 10;
            liqThreshold = nxt > LIQ_MAX ? LIQ_MAX : nxt;
        }
        if (out == 0 || amountIn == 0) { inLiquidate = false; return 0; }

        balanceOf[address(this)] -= amountIn;
        balanceOf[pair] += amountIn;
        emit Transfer(address(this), pair, amountIn);

        uint256 b0 = address(this).balance;
        IUniswapV2PairK(pair).swap(isTok0 ? 0 : out, isTok0 ? out : 0, address(this), new bytes(0));
        uint256 got = address(this).balance - b0;
        inLiquidate = false;

        // 0.3% 平台费（蝴蝶同款），支付失败并入分发
        uint256 fee = got * POST_FEE_BPS / 10000;
        uint256 rest = got - fee;
        if (fee > 0) {
            (bool ok,) = platform.call{value: fee}("");
            if (!ok) rest = got;
        }
        totalLiquidated += rest;
        if (rest > 0) _distributeTax(rest, address(0));
        return rest;
    }

    function _amountOut(uint256 amtIn, uint256 rIn, uint256 rOut) internal pure returns (uint256) {
        return amtIn * 997 * rOut / (rIn * 1000 + amtIn * 997);
    }

    function _reserves(address pair) internal view returns (uint256 rIn, uint256 rOut, bool isTok0) {
        (bool ok0, bytes memory t0) = pair.staticcall(abi.encodeWithSignature("token0()"));
        if (!ok0 || t0.length < 32) return (0, 0, false);
        address tok0 = abi.decode(t0, (address));
        isTok0 = tok0 == address(this);
        (bool ok, bytes memory ret) = pair.staticcall(abi.encodeWithSignature("getReserves()"));
        if (!ok || ret.length < 64) return (0, 0, false);
        (uint112 r0, uint112 r1,) = abi.decode(ret, (uint112, uint112, uint32));
        (rIn, rOut) = isTok0 ? (uint256(r0), uint256(r1)) : (uint256(r1), uint256(r0));
    }

    function _mainPair() internal returns (address pair) {
        pair = mainPair;
        if (pair != address(0)) return pair;
        (bool ok1, bytes memory f1) = router.staticcall(abi.encodeWithSignature("factory()"));
        if (!ok1 || f1.length < 32) return address(0);
        address fac = abi.decode(f1, (address));
        (bool ok2, bytes memory w1) = router.staticcall(abi.encodeWithSignature("WETH()"));
        if (!ok2 || w1.length < 32) return address(0);
        address weth = abi.decode(w1, (address));
        (bool ok3, bytes memory p3) = fac.staticcall(
            abi.encodeWithSignature("getPair(address,address)", address(this), weth));
        if (!ok3 || p3.length < 32) return address(0);
        pair = abi.decode(p3, (address));
        if (pair != address(0)) mainPair = pair;
    }

    function modulesCount() external view returns (uint256) { return modules.length; }
    receive() external payable {}
}
