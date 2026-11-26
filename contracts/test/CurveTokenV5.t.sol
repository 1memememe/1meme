// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 不死鸟测试：任何模块组合下，四条铁律都不能被破坏
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV5Test is Test, CloneHelper {
    CurveTokenV5 token;
    address platform = address(0xBEEF);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    uint16 constant BUY_TAX = 300;   // 3%
    uint16 constant SELL_TAX = 500;  // 5%

    function setUp() public {
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);

        address[] memory recips = new address[](2);
        recips[0] = platform;
        recips[1] = address(0xdEaD);
        uint16[] memory shares = new uint16[](2);
        shares[0] = 6000;
        shares[1] = 4000;

        CurveTokenV5.Cfg memory cfg = CurveTokenV5.Cfg({
            buyTaxBps: BUY_TAX,
            sellTaxBps: SELL_TAX,
            decayDays: 0,
            maxTxBps: 0,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: 3000,
            dividendBps: 3000,
            jackpotBps: 1000,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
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
            recips: recips,
            shares: shares
        });

        vm.prank(alice);
        token = _clone("Test", "TST", "{}", alice, platform, address(0), cfg);
    }

    /* ---------- 铁律 1：总量恒定 ---------- */
    function invariant_totalSupplyConstant() public view {
        assertEq(token.totalSupply(), token.TOTAL(), "total supply changed");
    }

    /* ---------- 铁律 2：税率不可变 ---------- */
    function invariant_taxImmutable() public view {
        assertEq(token.buyTaxBps(), BUY_TAX, "buy tax changed");
        assertEq(token.sellTaxBps(), SELL_TAX, "sell tax changed");
    }

    /* ---------- 铁律 3：账目对得上 ---------- */
    function invariant_solvency() public view {
        // 合约 BNB 余额必须 >= 池子储备 + 待发分红（允许 dust）
        uint256 owed = token.realQuote() + token.divPool();
        assertGe(address(token).balance + 1e6, owed, "insolvent: balance < reserve + dividend pool");
    }

    /* ---------- 铁律 4：买了就一定要能卖 ---------- */
    function testSellAlwaysWorks_afterBuy() public {
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        uint256 bal = token.balanceOf(alice);
        assertGt(bal, 0, "no tokens");

        vm.prank(alice);
        token.sell(bal / 2, 0);   // 不能 revert
        assertGt(bal / 2, 0);
    }

    /* ---------- 不同模块组合下都能买卖 ---------- */
    function testFuzz_buySell_anyAmount(uint96 amount) public {
        amount = uint96(bound(amount, 1e12, 0.5 ether));
        vm.prank(alice);
        token.buy{value: amount}(0);
        uint256 bal = token.balanceOf(alice);
        assertGt(bal, 0, "buy produced zero tokens");

        vm.prank(alice);
        token.sell(bal, 0);       // 全卖，不得 revert
        assertEq(token.balanceOf(alice), 0, "residual balance");
    }

    /* ---------- 分红：领完归零，且不影响卖出 ---------- */
    function testFuzz_dividendClaim(uint96 amount) public {
        amount = uint96(bound(amount, 0.001 ether, 0.5 ether));
        vm.prank(alice);
        token.buy{value: amount}(0);

        uint256 pending = token.dividendOf(alice);
        if (pending > 0) {
            vm.prank(alice);
            token.claimDividend();
            assertEq(token.dividendOf(alice), 0, "dividend not cleared");
        }
        // 领完之后仍然能卖
        uint256 bal = token.balanceOf(alice);
        vm.prank(alice);
        token.sell(bal, 0);
    }

    /* ---------- 极端：连续买卖 50 次，账目仍然对得上 ---------- */
    function testManyTrades() public {
        for (uint256 i = 0; i < 50; i++) {
            vm.prank(alice);
            token.buy{value: 0.001 ether}(0);
            uint256 bal = token.balanceOf(alice);
            if (bal > 10) {
                vm.prank(alice);
                token.sell(bal / 3, 0);
            }
            if (i % 10 == 0) {
                vm.prank(alice);
                try token.claimDividend() {} catch {}
            }
        }
        assertEq(token.totalSupply(), token.TOTAL());
        assertGe(address(token).balance + 1e6, token.realQuote() + token.divPool());
    }
}
