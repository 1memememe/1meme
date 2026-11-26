// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// V11 新增：进度递减税 / 里程碑销毁 / 持仓折扣
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV11Test is Test, CloneHelper {
    CurveTokenV5 token;
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);
    address dead = 0x000000000000000000000000000000000000dEaD;

    function _cfg(uint16 progEnd, uint256 burnAt, uint16 burnBps, uint16 holdDays, uint16 holdBps)
        internal view returns (CurveTokenV5.Cfg memory cfg)
    {
        address[] memory r = new address[](1);
        r[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        cfg = CurveTokenV5.Cfg({
            buyTaxBps: 1000,
            sellTaxBps: 1000,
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
            lockLpDays: 0,
            router: address(0),
            progTaxEndBps: progEnd,
            burnAtQuote: burnAt,
            burnAtBps: burnBps,
            holdDiscountDays: holdDays,
            holdDiscountBps: holdBps,
            transferTaxBps: 0,
            rampDays: 0,
            rampStartBps: 0,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 0,
            vestDays: 0,
            gradTarget: 15 ether,
            recips: r,
            shares: sh
        });
    }

    function _new(uint16 progEnd, uint256 burnAt, uint16 burnBps, uint16 holdDays, uint16 holdBps) internal {
        vm.prank(creator);
        token = _clone("V11", "V11", "{}", creator, platform, address(0), _cfg(progEnd, burnAt, burnBps, holdDays, holdBps));
        vm.deal(alice, 100 ether);
    }

    /// 进度递减税：募资越多，税越低
    function test_progressiveTax() public {
        _new(100, 0, 0, 0, 0);   // 起始 10%，进度 100% 时 1%
        uint256 t0 = token.currentTax(true);
        vm.prank(alice);
        token.buy{value: 3 ether}(0);            // 募到约 3/15 = 20%
        uint256 t1 = token.currentTax(true);
        assertEq(t0, 1000, "start tax wrong");
        assertLt(t1, t0, "tax should decrease with progress");
        assertGt(t1, 100, "tax should not go below end");
    }

    /// 里程碑销毁：达到阈值烧一次，之后不再烧
    function test_milestoneBurn() public {
        _new(0, 0.5 ether, 1000, 0, 0);          // 募到 0.5 BNB 烧 10% 储备
        uint256 deadBefore = token.balanceOf(dead);
        vm.prank(alice);
        token.buy{value: 1 ether}(0);
        uint256 burned = token.balanceOf(dead) - deadBefore;
        assertGt(burned, 0, "milestone not triggered");
        assertTrue(token.milestoneBurned(), "flag not set");

        // 再买一次不应再烧
        uint256 after1 = token.balanceOf(dead);
        vm.prank(alice);
        token.buy{value: 0.5 ether}(0);
        assertEq(token.balanceOf(dead), after1, "burned twice");
    }

    /// 持仓折扣：拿满天数后卖出税降低
    function test_holdDiscount() public {
        _new(0, 0, 0, 7, 5000);                  // 持有 7 天后卖出税减半
        vm.prank(alice);
        token.buy{value: 0.5 ether}(0);

        uint256 taxNow = token.currentTaxFor(false, alice);
        vm.warp(block.timestamp + 8 days);
        uint256 taxLater = token.currentTaxFor(false, alice);
        assertEq(taxNow, 1000, "base sell tax wrong");
        assertEq(taxLater, 500, "discount not applied");
    }

    /// 总量恒定（普通测试，非 invariant）
    function test_supplyConstant() public {
        _new(0, 0, 0, 0, 0);
        vm.prank(alice);
        token.buy{value: 1 ether}(0);
        assertEq(token.totalSupply(), token.TOTAL());
    }
}
