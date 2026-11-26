// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {VolumeRankMod} from "../kit/mod_volumeRank.sol";

contract VolumeRankModTest is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function modVR(bytes memory data) internal returns (VolumeRankMod) {
        return VolumeRankMod(payable(address(new ModProxy(address(new VolumeRankMod()), token, data))));
    }

    function setUp() public {
        vm.deal(token, 10 ether);
    }

    function test_accumulatesVolume() public {
        VolumeRankMod m = modVR("");
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);
        vm.prank(token); m.onSell(bob, 50, 0.3 ether);
        assertEq(m.volume(alice), 0.1 ether, "alice vol");
        assertEq(m.volume(bob), 0.3 ether, "bob vol");
        assertEq(m.totalVolume(), 0.4 ether, "total");
    }

    function test_pendingOnlyAfterGraduation() public {
        VolumeRankMod m = modVR("");
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);
        vm.prank(token); m.onTax{value: 0.4 ether}(0.4 ether);
        assertEq(m.pending(alice), 0, "before period end");
        vm.warp(8 days);
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);   // 触发周期滚动
        // alice 占 100% 交易量 → 全池
        assertEq(m.pending(alice), 0.4 ether, "after roll");
    }

    function test_proportionalByVolume() public {
        VolumeRankMod m = modVR("");
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);
        vm.prank(token); m.onBuy(bob, 100, 0.3 ether);
        vm.prank(token); m.onTax{value: 0.8 ether}(0.8 ether);
        vm.warp(8 days);
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);   // 触发滚动
        assertEq(m.pending(alice), 0.2 ether, "alice 1/4");
        assertEq(m.pending(bob), 0.6 ether, "bob 3/4");
    }

    function test_hooksOnlyToken() public {
        VolumeRankMod m = modVR("");
        vm.prank(bob);
        vm.expectRevert(bytes("only token"));
        m.onBuy(bob, 10, 1);
    }

    function test_claimOnce() public {
        VolumeRankMod m = modVR("");
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);
        vm.prank(token); m.onTax{value: 0.4 ether}(0.4 ether);
        vm.warp(8 days);
        vm.prank(token); m.onBuy(alice, 100, 0.1 ether);   // 触发滚动
        uint256 before = alice.balance;
        vm.prank(alice); m.claim();
        assertEq(alice.balance - before, 0.4 ether, "claimed");
        assertEq(m.pending(alice), 0, "zero after");
        vm.expectRevert(bytes("none"));
        vm.prank(alice); m.claim();
    }
}
