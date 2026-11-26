// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// V8 新增：推荐返佣 + 悬崖期
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV8Test is Test, CloneHelper {
    CurveTokenV5 token;
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);      // 推荐人

    uint16 constant BUY_TAX = 500;
    uint16 constant SELL_TAX = 500;
    uint16 constant REF_BPS = 2000;    // 税收 20% 给推荐人
    uint16 constant VEST_DAYS = 100;
    uint16 constant CLIFF_DAYS = 30;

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
            buybackBps: 0,
            dividendBps: 0,
            jackpotBps: 0,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
            referralBps: REF_BPS,
            cliffDays: CLIFF_DAYS,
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
            jackpotEvery: 0,
            vestDays: VEST_DAYS,
            gradTarget: 15 ether,
            recips: r,
            shares: sh
        });
    }

    function setUp() public {
        vm.deal(alice, 100 ether);
        vm.prank(creator);
        token = _clone("V8", "V8", "{}", creator, platform, address(0), _cfg());
    }

    /// 推荐返佣：推荐人拿到税收的 20%
    function test_referralPaid() public {
        uint256 before = bob.balance;
        vm.prank(alice);
        token.buyWithRef{value: 0.01 ether}(0, bob);

        assertEq(token.referrer(alice), bob, "referrer not bound");
        uint256 paid = bob.balance - before;
        // 0.01 * 5% = 0.0005 税，其中 20% = 0.0001
        assertApproxEqRel(paid, 0.0001 ether, 0.05e18, "referral amount off");
    }

    /// 绑定一次后，后续买入也自动分给推荐人
    function test_referralSticky() public {
        vm.prank(alice);
        token.buyWithRef{value: 0.01 ether}(0, bob);

        uint256 before = bob.balance;
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);      // 不带 ref 参数
        assertGt(bob.balance, before, "referral not sticky");
    }

    /// 自荐无效
    function test_referralSelfIgnored() public {
        vm.prank(alice);
        token.buyWithRef{value: 0.01 ether}(0, alice);
        assertEq(token.referrer(alice), address(0), "self referral should be ignored");
    }

    /// 悬崖期：前 30 天一分拿不到
    function test_cliffBlocksClaim() public {
        // 测试合约就是 token 的 factory（_clone 由本合约调用）
        vm.deal(address(this), 1 ether);
        token._creatorBuy{value: 0.01 ether}(0.01 ether);

        assertGt(token.vestTotal(), 0, "nothing vested");
        assertEq(token.vestedAvailable(), 0, "cliff should block");

        vm.warp(block.timestamp + 29 days);
        assertEq(token.vestedAvailable(), 0, "still in cliff");

        vm.warp(block.timestamp + 2 days);     // 第 31 天
        assertGt(token.vestedAvailable(), 0, "after cliff should unlock");

        vm.warp(block.timestamp + 200 days);   // 全部解锁
        assertEq(token.vestedAvailable(), token.vestTotal(), "full vest");
    }

    /// 四条铁律在 V8 仍然成立
    function invariant_v8() public view {
        assertEq(token.totalSupply(), token.TOTAL());
        assertEq(token.buyTaxBps(), BUY_TAX);
        assertEq(token.sellTaxBps(), SELL_TAX);
        assertGe(address(token).balance + 1e6,
                token.realQuote() + token.divPool() + token.lpReserve() + token.jackpot());
    }
}
