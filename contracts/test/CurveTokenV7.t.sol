// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// V7 新增模块测试：交易销毁 / 税收加池 / 创作者分成
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV7Test is Test, CloneHelper {
    CurveTokenV5 token;
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);
    address dead = 0x000000000000000000000000000000000000dEaD;

    uint16 constant BUY_TAX = 500;
    uint16 constant SELL_TAX = 500;
    uint16 constant BURN_BPS = 200;    // 每笔烧 2%
    uint16 constant LP_BPS = 2000;     // 税收 20% 预留建池
    uint16 constant CREATOR_BPS = 1000;// 税收 10% 给创作者

    function _cfg() internal view returns (CurveTokenV5.Cfg memory) {
        address[] memory r = new address[](1);
        r[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        return CurveTokenV5.Cfg({
            buyTaxBps: BUY_TAX,
            sellTaxBps: SELL_TAX,
            decayDays: 0,
            maxTxBps: 0,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: 2000,
            dividendBps: 2000,
            jackpotBps: 1000,
            burnBps: BURN_BPS,
            lpBps: LP_BPS,
            creatorBps: CREATOR_BPS,
            referralBps: 0,
            cliffDays: 0,
            lockLpDays: 0,
            router: address(0),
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
            jackpotEvery: 10,
            vestDays: 0,
            gradTarget: 15 ether,
            recips: r,
            shares: sh
        });
    }

    function setUp() public {
        vm.deal(alice, 100 ether);
        vm.prank(creator);
        token = _clone("V7", "V7", "{}", creator, platform, address(0), _cfg());
    }

    /// 交易销毁：买到的代币里 2% 进黑洞（关掉回购，隔离变量）
    function test_burnOnBuy() public {
        CurveTokenV5.Cfg memory c = _cfg();
        c.buybackBps = 0;            // 回购也会烧币，先关掉
        CurveTokenV5 t2;
        vm.prank(creator);
        t2 = _clone("B", "B", "{}", creator, platform, address(0), c);
        uint256 deadBefore = t2.balanceOf(dead);
        vm.prank(alice);
        t2.buy{value: 0.01 ether}(0);
        uint256 got = t2.balanceOf(alice);
        uint256 burned = t2.balanceOf(dead) - deadBefore;
        assertGt(burned, 0, "nothing burned");
        assertApproxEqRel(burned * 100, got * 2, 0.05e18, "burn ratio off");
    }

    function _unusedBurnOld() internal {
        uint256 deadBefore = token.balanceOf(dead);
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        uint256 got = token.balanceOf(alice);
        uint256 burned = token.balanceOf(dead) - deadBefore;
        assertGt(burned, 0, "nothing burned");
        // 烧掉的应约为到手的 2/98
        assertApproxEqRel(burned * 100, got * 2, 0.05e18, "burn ratio off");
    }

    /// 税收加池：lpReserve 累加，且账目仍然对得上
    function test_lpReserveAccumulates() public {
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        assertGt(token.lpReserve(), 0, "lpReserve empty");
        assertGe(address(token).balance + 1e6,
                token.realQuote() + token.divPool() + token.lpReserve() + token.jackpot(),
                "insolvent after lp accrual");
    }

    /// 创作者分成：税收的 10% 到创作者钱包
    function test_creatorFee() public {
        uint256 before = creator.balance;
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        assertGt(creator.balance, before, "creator got nothing");
        // 0.01 * 5% 税 * 10% ≈ 0.00005 BNB
        assertApproxEqRel(creator.balance - before, 0.00005 ether, 0.2e18, "creator fee amount off");
    }

    /// 卖出也要烧
    function test_burnOnSell() public {
        vm.prank(alice);
        token.buy{value: 0.02 ether}(0);
        uint256 bal = token.balanceOf(alice);
        uint256 deadBefore = token.balanceOf(dead);
        vm.prank(alice);
        token.sell(bal / 2, 0);
        assertGt(token.balanceOf(dead), deadBefore, "nothing burned on sell");
    }

    /// 三条铁律在 V7 仍然成立
    function invariant_v7() public view {
        assertEq(token.totalSupply(), token.TOTAL());
        assertEq(token.buyTaxBps(), BUY_TAX);
        assertEq(token.sellTaxBps(), SELL_TAX);
        assertGe(address(token).balance + 1e6,
                token.realQuote() + token.divPool() + token.lpReserve() + token.jackpot());
    }
}
