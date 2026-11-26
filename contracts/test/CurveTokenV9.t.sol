// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 假路由：记录参数并给 token 合约发一个假 LP 代币
contract MockRouter {
    address public lastTo;
    uint256 public lastEth;
    bool public called;
    function addLiquidityETH(address, uint, uint, uint, address to, uint) external payable returns (uint, uint, uint) {
        lastTo = to; lastEth = msg.value; called = true;
        return (1, 1, 1);
    }
    function addLiquidity(address, address, uint, uint, uint, uint, address, uint) external returns (uint, uint, uint) {
        return (1, 1, 1);
    }
    receive() external payable {}
}

/// 假 Pancake 工厂：getPair 永远返回同一个地址（用 immutable 嵌入代码，配合 vm.etch）
contract MockPairFactory {
    address public immutable pair;
    constructor(address p) { pair = p; }
    function getPair(address, address) external view returns (address) { return pair; }
}

contract FakeLP {
    mapping(address => uint256) public balanceOf;
    function mint(address to, uint256 amt) external { balanceOf[to] += amt; }
    function transfer(address to, uint256 amt) external returns (bool) { balanceOf[msg.sender] -= amt; balanceOf[to] += amt; return true; }
}

/// V9：LP 锁定期
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV9Test is Test, CloneHelper {
    CurveTokenV5 token;
    MockRouter router;
    FakeLP lp;

    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);

    uint16 constant LOCK_DAYS = 7;

    function _cfg(address r) internal view returns (CurveTokenV5.Cfg memory) {
        address[] memory rec = new address[](1);
        rec[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        return CurveTokenV5.Cfg({
            buyTaxBps: 0,
            sellTaxBps: 0,
            decayDays: 0,
            maxTxBps: 0,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: 0,
            dividendBps: 0,
            jackpotBps: 0,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
            referralBps: 0,
            cliffDays: 0,
            lockLpDays: LOCK_DAYS,
            router: r,
            progTaxEndBps: 0,
            burnAtQuote: 0,
            burnAtBps: 0,
            holdDiscountDays: 0,
            holdDiscountBps: 0,
            transferTaxBps: 0,
            rampDays: 0,
            rampStartBps: 0,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 0,
            vestDays: 0,
            gradTarget: 0.01 ether,
            recips: rec,
            shares: sh
        });
    }

    function setUp() public {
        router = new MockRouter();
        lp = new FakeLP();
        vm.deal(alice, 100 ether);
        // 把假工厂的代码放到 Pancake 工厂地址上，让 _safePair 能拿到 lp
        MockPairFactory mf = new MockPairFactory(address(lp));
        vm.etch(0xcA143Ce32Fe78f1f7019d7d551a6402fC5350c73, address(mf).code);
        vm.prank(creator);
        token = _clone("V9", "V9", "{}", creator, platform, address(0), _cfg(address(router)));
    }

    /// V18：毕业时 LP 一律打给黑洞，永久不可撤
    function test_lpBurnedOnGraduation() public {
        vm.prank(alice);
        token.buy{value: 0.02 ether}(0);          // 超过 0.01 毕业线

        assertTrue(token.graduated(), "not graduated");
        assertTrue(router.called(), "router not called");
        assertEq(router.lastTo(), address(0xdead), "LP must go to dead address");
    }

    /// 铁律仍然成立
    function invariant_v9() public view {
        assertEq(token.totalSupply(), token.TOTAL());
    }
}
