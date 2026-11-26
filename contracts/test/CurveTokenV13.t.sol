// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// V13：转让税 / 空投工具 / 渐进限额
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV13Test is Test, CloneHelper {
    CurveTokenV5 token;
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address dead = 0x000000000000000000000000000000000000dEaD;

    function _cfg(uint16 tt, uint16 rampDays, uint16 rampStart, uint16 maxTx)
        internal view returns (CurveTokenV5.Cfg memory cfg)
    {
        address[] memory r = new address[](1);
        r[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        cfg = CurveTokenV5.Cfg({
            buyTaxBps: 0,
            sellTaxBps: 0,
            decayDays: 0,
            maxTxBps: maxTx,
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
            progTaxEndBps: 0,
            burnAtQuote: 0,
            burnAtBps: 0,
            holdDiscountDays: 0,
            holdDiscountBps: 0,
            transferTaxBps: tt,
            rampDays: rampDays,
            rampStartBps: rampStart,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 0,
            vestDays: 0,
            gradTarget: 15 ether,
            recips: r,
            shares: sh
        });
    }

    function _new(uint16 tt, uint16 rd, uint16 rs, uint16 maxTx) internal {
        vm.prank(creator);
        token = _clone("V13", "V13", "{}", creator, platform, address(0), _cfg(tt, rd, rs, maxTx));
        vm.deal(alice, 100 ether);
        vm.deal(creator, 100 ether);
    }

    function _buy(address who, uint256 amt) internal {
        vm.prank(who);
        token.buy{value: amt}(0);
    }

    /// 转让税：钱包转钱包被抽税，接收方少收
    function test_transferTax() public {
        _new(200, 0, 0, 0);                       // 2% 转让税
        _buy(alice, 0.5 ether);
        uint256 bal = token.balanceOf(alice);
        uint256 half = bal / 2;
        uint256 before = token.balanceOf(bob);
        uint256 deadBefore = token.balanceOf(dead);

        vm.prank(alice);
        token.transfer(bob, half);

        uint256 got = token.balanceOf(bob) - before;
        uint256 burned = token.balanceOf(dead) - deadBefore;
        assertEq(got + burned, half, "amount not conserved");
        assertGt(burned, 0, "no transfer tax");
    }

    /// 买卖不受转让税影响
    function test_buySellNoTransferTax() public {
        _new(500, 0, 0, 0);
        uint256 start = token.balanceOf(dead);
        _buy(alice, 0.5 ether);
        assertEq(token.balanceOf(dead), start, "buy charged transfer tax");
    }

    /// 空投：创建者批量发币
    function test_airdrop() public {
        _new(0, 0, 0, 0);
        _buy(creator, 1 ether);

        address[] memory to = new address[](2);
        to[0] = alice; to[1] = bob;
        uint256[] memory amts = new uint256[](2);
        amts[0] = 1000e18; amts[1] = 2000e18;

        vm.prank(creator);
        token.airdrop(to, amts);

        assertEq(token.balanceOf(alice), 1000e18);
        assertEq(token.balanceOf(bob), 2000e18);
    }

    /// 非创建者不能空投
    function test_airdropOnlyCreator() public {
        _new(0, 0, 0, 0);
        _buy(alice, 1 ether);
        address[] memory to = new address[](1);
        to[0] = bob;
        uint256[] memory amts = new uint256[](1);
        amts[0] = 1;
        vm.prank(alice);
        vm.expectRevert();
        token.airdrop(to, amts);
    }

    /// 渐进限额：起始上限小，随时间放大
    function test_rampLimit() public {
        _new(0, 10, 100, 2000);                   // 10 天从 1% 放到 20%
        uint256 cap0 = token.effectiveMaxTxBps();
        vm.warp(block.timestamp + 5 days);
        uint256 cap5 = token.effectiveMaxTxBps();
        vm.warp(block.timestamp + 6 days);
        uint256 cap11 = token.effectiveMaxTxBps();

        assertEq(cap0, 100, "start cap wrong");
        assertGt(cap5, cap0, "should grow");
        assertLt(cap5, 2000, "should not reach max yet");
        assertEq(cap11, 2000, "should reach max");
    }

    function test_supplyConstant() public {
        _new(200, 0, 0, 0);
        _buy(alice, 1 ether);
        vm.prank(alice);
        token.transfer(bob, 1000e18);
        assertEq(token.totalSupply(), token.TOTAL());
    }
}
