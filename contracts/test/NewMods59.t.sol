// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {KernelV2, ModReq} from "../kit/KernelV2.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {IModule} from "../kit/IModule.sol";

interface IERC20Lite {
    function transferFrom(address, address, uint256) external returns (bool);
    function transfer(address, uint256) external returns (bool);
    function balanceOf(address) external view returns (uint256);
}

contract V2Token is KernelV2 {
    constructor(string memory n, string memory s, string memory mt, address cr, address pf, address rt, P memory p, ModReq[] memory reqs)
        KernelV2(n, s, mt, cr, pf, rt, p, reqs) {}
}

contract RecorderMod is IModule {
    address public token; bool public initialized;
    uint256 public pot;
    uint256 public lastBuyPaid;
    uint256 public lastSellTokens;
    uint256 public lastTransfer;
    address public lastBuyer;
    function init(address t, bytes memory) external { require(!initialized, "init"); initialized = true; token = t; }
    modifier onlyToken() { require(msg.sender == token, "only token"); _; }
    function onTax(uint256) external payable override onlyToken { pot += msg.value; }
    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { lastBuyer = buyer; lastBuyPaid = paid; }
    function onSell(address, uint256 tokensIn, uint256) external override onlyToken { lastSellTokens = tokensIn; }
    function onGraduated(address, uint256) external override onlyToken {}
    function onTransfer(address, address, uint256 v) external onlyToken { lastTransfer = v; }   // IModule 未声明该钩子
    receive() external payable {}
}

contract FakeFactory {
    function isImpl(address) external pure returns (bool) { return true; }
    function createModule(address impl, bytes calldata data) external returns (address) {
        return address(new ModProxy(impl, msg.sender, data));
    }
    // 由工厂部署内核（msg.sender=工厂，与生产环境一致）
    function launch(string memory n, string memory s, address cr, address pf, address rt, KernelV2.P memory p, ModReq[] memory reqs)
        external returns (V2Token) {
        return new V2Token(n, s, "{}", cr, pf, rt, p, reqs);
    }
}

contract MockFactory {
    mapping(bytes32 => address) public pairs;
    function setPair(address t, address w, address p) external { pairs[keccak256(abi.encodePacked(t, w))] = p; }
    function getPair(address t, address w) external view returns (address) { return pairs[keccak256(abi.encodePacked(t, w))]; }
}

contract MockRouterK {
    address public immutable factory;
    address public immutable weth;
    address public pair;
    constructor(address f, address w) { factory = f; weth = w; }
    function WETH() external view returns (address) { return weth; }
    function setPair(address p) external { pair = p; }
    function addLiquidityETH(address token, uint256 amountTokenDesired, uint256, uint256, address, uint256)
        external payable returns (uint256, uint256, uint256) {
        IERC20Lite(token).transferFrom(msg.sender, pair, amountTokenDesired);
        return (amountTokenDesired, msg.value, 1);
    }
}

contract MockPair {
    address public token;
    uint256 public reserve0;   // token
    uint256 public reserve1;   // bnb
    constructor(address t) { token = t; }
    function setToken(address t) external { token = t; }
    function setReserves(uint256 r0, uint256 r1) external { reserve0 = r0; reserve1 = r1; }
    function token0() external view returns (address) { return token; }
    function getReserves() external view returns (uint112, uint112, uint32) {
        return (uint112(reserve0), uint112(reserve1), 0);
    }
    function swap(uint256 a0, uint256 a1, address to, bytes calldata) external {
        if (a0 > 0) { reserve0 -= a0; IERC20Lite(token).transfer(to, a0); }
        if (a1 > 0) { reserve1 -= a1; (bool ok,) = to.call{value: a1}(""); require(ok); }
    }
    receive() external payable {}
}

/// 内核 V2.1（蝴蝶模式）测试：毕业后税代币累积→清算→合成钩子
contract NewMods59Test is Test {
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0C);
    address platformAddr = address(0xFEE);
    address wethAddr = address(0xEEEE);
    address ZERO = address(0);

    V2Token token;
    RecorderMod rec;
    MockPair pair;
    MockRouterK router;

    function setUp() public {
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function test_v21_full_flow() public {
        RecorderMod impl = new RecorderMod();
        // 内核构造里 FakeFactory.createModule 的 msg.sender = 代币地址本身；
        // RecorderMod.init 只记 token 地址，不校验 —— 不需要地址预测
        FakeFactory ff = new FakeFactory();

        // mock DEX 栈（pair 的 token 先占位 0，稍后 setToken）
        pair = new MockPair(address(0));
        MockFactory mf = new MockFactory();
        router = new MockRouterK(address(mf), wethAddr);
        router.setPair(address(pair));

        // 部署内核：reqs 用已登记的 impl（FakeFactory 全 true）
        ModReq[] memory reqs = new ModReq[](1);
        reqs[0] = ModReq({impl: address(impl), initData: ""});
        KernelV2.P memory P = KernelV2.P({
            buyTaxBps: 0, sellTaxBps: 0, transferTaxBps: 100, decayDays: 0, progTaxEndBps: 0,
            holdDays: 0, holdDiscountBps: 0, maxTxBps: 0, maxWalletBps: 0, snipeBlocks: 0,
            snipeMaxWei: 0, referralBps: 0, moduleBps: 10000, cliffDays: 0, vestDays: 0,
            vestBps: 0, whitelistUntil: 0, gradTarget: 0.001 ether, recips: new address[](0),
            shares: new uint16[](0), moduleShares: new uint16[](0), lpBps: 0, burnBps: 0,
            rampDays: 0, rampStartBps: 0, nftGate: ZERO, burnAtQuote: 0, burnAtBps: 0
        });
        token = ff.launch("T", "T", alice, platformAddr, address(router), P, reqs);
        pair.setToken(address(token));
        mf.setPair(address(token), wethAddr, address(pair));

        // 内盘买入 → 毕业
        vm.prank(alice);
        token.buy{value: 0.0012 ether}(0);
        assertTrue(token.graduated(), "graduated");
        // 毕业把合约代币全转给了 pair（mock router transferFrom）
        assertEq(IERC20Lite(address(token)).balanceOf(address(token)), 0, "contract tokens drained at grad");

        // 毕业后 DEX 模拟：pair → bob 转账 1000 枚（税 1% → 10 枚进合约）
        vm.prank(address(pair));
        token.transfer(bob, 1000e18);
        rec = RecorderMod(payable(token.modules(0)));
        assertEq(rec.lastBuyPaid(), 990e18, "synthesized onBuy paid = net transfer amount");
        assertEq(rec.lastBuyer(), bob, "synthesized buyer");
        assertEq(IERC20Lite(address(token)).balanceOf(address(token)), 10e18, "tax accumulates");

        // 钱包互转 → onTransfer
        vm.prank(bob);
        token.transfer(carol, 100e18);
        assertEq(rec.lastTransfer(), 99e18, "wallet transfer fires onTransfer");

        // 攒税到阈值（初始 20 万枚）：pair 持币 ≈200M，转账 20,000,000 枚 → 税 200,000
        uint256 pairTok = IERC20Lite(address(token)).balanceOf(address(pair));
        vm.prank(address(pair));
        token.transfer(bob, 20_000_000e18);
        assertEq(IERC20Lite(address(token)).balanceOf(address(token)), 200_011e18, "tax accumulated (incl. wallet-transfer tax)");
        // pair 实际代币余额：pairTok - 20,000,000（bob 实收 19.8M + 税 200k）
        uint256 pairActual = pairTok - 20_000_000e18;
        vm.deal(address(pair), 1000 ether);
        pair.setReserves(pairActual, 1000 ether);

        // 清算（任何人可调）
        uint256 platBefore = platformAddr.balance;
        uint256 potBefore = rec.pot();
        uint256 restOut = token.liquidate();   // 返回的是扣费后的分发额
        assertGt(restOut, 0, "liquidation produced BNB");
        // 平台费 0.3%：fee = gross*30/10000，rest = gross*9970/10000 → fee = rest*30/9970
        assertGt(platformAddr.balance - platBefore, 0, "platform got 0.3% fee");
        assertEq(platformAddr.balance - platBefore, restOut * 30 / 9970, "exact 0.3%");
        assertEq(rec.pot() - potBefore, restOut, "rest to module onTax");
        assertGt(token.liqThreshold(), 200_000e18, "healthy liquidation raises threshold");
        // 合约代币余额 = 剩余的税代币（本次全卖）→ 0
        assertEq(IERC20Lite(address(token)).balanceOf(address(token)), 0, "tax tokens liquidated");
    }
}
