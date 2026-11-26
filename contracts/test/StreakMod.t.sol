// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {StreakMod} from "../kit/mod_streak.sol";

contract StreakModTest is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function modSK(bytes memory data) internal returns (StreakMod) {
        return StreakMod(payable(address(new ModProxy(address(new StreakMod()), token, data))));
    }

    function setUp() public {
        vm.deal(token, 10 ether);
    }

    function test_notEligibleBeforeDays() public {
        StreakMod m = modSK(abi.encode(uint256(7)));
        vm.prank(token); m.onBuy(alice, 100, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        assertEq(m.pending(alice), 0.1 ether, "accrued");
        vm.expectRevert(bytes("not yet"));
        vm.prank(alice); m.claim();
    }

    function test_claimAfterDays() public {
        StreakMod m = modSK(abi.encode(uint256(7)));
        vm.prank(token); m.onBuy(alice, 100, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        vm.warp(block.timestamp + 8 days);
        uint256 before = alice.balance;
        vm.prank(alice); m.claim();
        assertEq(alice.balance - before, 0.1 ether, "claimed");
        assertEq(m.pending(alice), 0, "after");
    }

    function test_sellReducesWeight() public {
        StreakMod m = modSK(abi.encode(uint256(7)));
        vm.prank(token); m.onBuy(alice, 100, 0);
        vm.prank(token); m.onBuy(bob, 300, 0);
        vm.prank(token); m.onSell(alice, 60, 0);       // alice 剩 40
        vm.prank(token); m.onTax{value: 0.34 ether}(0.34 ether);  // 权重 40:300
        vm.warp(block.timestamp + 8 days);
        assertEq(m.pending(alice), 0.04 ether, "alice");
        assertEq(m.pending(bob), 0.3 ether, "bob");
    }

    function test_hooksOnlyToken() public {
        StreakMod m = modSK(abi.encode(uint256(7)));
        vm.prank(bob);
        vm.expectRevert(bytes("only token"));
        m.onBuy(bob, 10, 0);
    }

        function test_undistributedBeforeMembers() public {
        StreakMod m = modSK(abi.encode(uint256(7)));
        vm.prank(token); m.onTax{value: 0.5 ether}(0.5 ether);
        assertEq(m.undistributed(), 0.5 ether, "undist");
        vm.prank(token); m.onBuy(alice, 100, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        assertEq(m.pending(alice), 0.6 ether, "rollover");
    }
}
