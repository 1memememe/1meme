// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CloneHelper} from "./CloneHelper.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 假 NFT：按地址表返回余额
contract MockNFT {
    mapping(address => uint256) public balanceOf;
    function set(address who, uint256 amt) external { balanceOf[who] = amt; }
}

/// V16：NFT 门控 + 白名单预售期
contract CurveTokenV16Test is Test, CloneHelper {
    CurveTokenV5 token;
    MockNFT nft;
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function _cfg(address gate, uint64 until) internal view returns (CurveTokenV5.Cfg memory cfg) {
        address[] memory r = new address[](1);
        r[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        cfg = CurveTokenV5.Cfg({
            buyTaxBps: 0, sellTaxBps: 0, decayDays: 0, maxTxBps: 0, maxWalletBps: 0,
            snipeBlocks: 0, snipeMaxWei: 0, buybackBps: 0, dividendBps: 0, jackpotBps: 0,
            burnBps: 0, lpBps: 0, creatorBps: 0, referralBps: 0, cliffDays: 0, lockLpDays: 0,
            router: address(0), progTaxEndBps: 0, burnAtQuote: 0, burnAtBps: 0,
            holdDiscountDays: 0, holdDiscountBps: 0, transferTaxBps: 0, rampDays: 0, rampStartBps: 0,
            nftGate: gate, whitelistUntil: until,
            jackpotEvery: 0, vestDays: 0, gradTarget: 15 ether, recips: r, shares: sh
        });
    }

    function setUp() public {
        nft = new MockNFT();
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    /// NFT 门控：没有 NFT 买不了，有 NFT 可以买
    function test_nftGate() public {
        vm.prank(creator);
        token = _clone("G", "G", "{}", creator, platform, address(0), _cfg(address(nft), 0));

        vm.prank(alice);
        vm.expectRevert(bytes("need nft"));
        token.buy{value: 0.01 ether}(0);

        nft.set(alice, 1);
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        assertGt(token.balanceOf(alice), 0);
    }

    /// 白名单：预售期内只有白名单能买
    function test_whitelistPhase() public {
        uint64 until = uint64(block.timestamp + 1 hours);
        vm.prank(creator);
        token = _clone("W", "W", "{}", creator, platform, address(0), _cfg(address(0), until));

        vm.prank(bob);
        vm.expectRevert(bytes("not whitelisted"));
        token.buy{value: 0.01 ether}(0);

        address[] memory who = new address[](1);
        who[0] = bob;
        vm.prank(creator);
        token.setWhitelist(who, true);

        vm.prank(bob);
        token.buy{value: 0.01 ether}(0);
        assertGt(token.balanceOf(bob), 0);
    }

    /// 预售期结束后任何人都能买
    function test_whitelistExpires() public {
        uint64 until = uint64(block.timestamp + 1 hours);
        vm.prank(creator);
        token = _clone("W2", "W2", "{}", creator, platform, address(0), _cfg(address(0), until));

        vm.warp(block.timestamp + 2 hours);
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);   // 不报错
        assertGt(token.balanceOf(alice), 0);
    }

    /// 非创建者不能改白名单
    function test_whitelistOnlyCreator() public {
        vm.prank(creator);
        token = _clone("W3", "W3", "{}", creator, platform, address(0), _cfg(address(0), uint64(block.timestamp + 1 hours)));
        address[] memory who = new address[](1);
        who[0] = alice;
        vm.prank(alice);
        vm.expectRevert();
        token.setWhitelist(who, true);
    }
}
