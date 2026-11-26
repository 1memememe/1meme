// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {EarlyBirdMod} from "../kit/mod_earlyBird.sol";

contract EarlyBirdModTest is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA401);

    function modEB(bytes memory data) internal returns (EarlyBirdMod) {
        return EarlyBirdMod(payable(address(new ModProxy(address(new EarlyBirdMod()), token, data))));
    }

    function setUp() public {
        vm.deal(address(this), 10 ether);
        vm.deal(token, 10 ether);
    }

    function test_firstNEnrolledWithRankWeights() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(2)));
        vm.prank(token);
        m.onBuy(alice, 1, 0);            // 第 1 名 → 权重 2
        vm.prank(token);
        m.onBuy(bob, 1, 0);              // 第 2 名 → 权重 1
        vm.prank(token);
        m.onBuy(carol, 1, 0);            // 第 3 名 → 不进
        assertEq(m.memberCount(), 2, "members");
        assertEq(m.weight(alice), 2, "w1");
        assertEq(m.weight(bob), 1, "w2");
        assertEq(m.weight(carol), 0, "w3");
    }

    function test_taxDistributedByRank() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(2)));
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onBuy(bob, 1, 0);
        vm.prank(token); m.onTax{value: 0.3 ether}(0.3 ether);          // 权重 2:1 → 0.2 / 0.1
        assertEq(m.pending(alice), 0.2 ether, "alice");
        assertEq(m.pending(bob), 0.1 ether, "bob");
    }

    function test_undistributedWhenNoMembers() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(2)));
        vm.prank(token); m.onTax{value: 0.5 ether}(0.5 ether);          // 还没有会员
        assertEq(m.undistributed(), 0.5 ether, "undist");
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);          // 0.5+0.1 全给 alice
        assertEq(m.pending(alice), 0.6 ether, "rollover");
    }

    function test_claim() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(1)));
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.2 ether}(0.2 ether);
        uint256 before = alice.balance;
        vm.prank(alice); m.claim();
        assertEq(alice.balance - before, 0.2 ether, "claimed");
        assertEq(m.pending(alice), 0, "after");
    }

    function test_hooksOnlyToken() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(2)));
        vm.prank(bob);
        vm.expectRevert(bytes("only token"));
        m.onBuy(bob, 1, 0);
    }

        function test_nonMemberClaimReverts() public {
        EarlyBirdMod m = modEB(abi.encode(uint256(1)));
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        vm.expectRevert(bytes("none"));
        vm.prank(bob); m.claim();
    }
}
