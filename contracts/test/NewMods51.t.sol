// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {MlmTierMod} from "../kit/mod_mlmTier.sol";
import {MlmThreeMod} from "../kit/mod_mlmThree.sol";
import {RefRankMod} from "../kit/mod_refRank.sol";
import {TeamGradBonusMod} from "../kit/mod_teamGradBonus.sol";

contract NewMods51Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA201);

    function setUp() public {
        vm.deal(token, 30 ether);
        vm.deal(address(this), 30 ether);
        vm.deal(alice, 1 ether);
        vm.deal(bob, 1 ether);
    }

    function proxy(address impl) internal returns (address) {
        address m = address(new ModProxy(impl, token, ""));
        vm.deal(m, 30 ether);
        return m;
    }
    function xfer(address m, address from, address to, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onTransfer(address,address,uint256)", from, to, v));
        require(ok, "xfer");
    }
    function buy(address m, address who, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, 1000, paid));
        require(ok, "buy");
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v));
        require(ok, "tax");
    }
    function grad(address m, address pair) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", pair, 1 ether));
        require(ok, "grad");
    }

    // 转账 ≥1 枚即绑定上级（仅本币、仅未买过的新地址）
    function test_transferBinds() public {
        address m = proxy(address(new MlmTierMod()));
        tax(m, 1 ether);
        xfer(m, alice, bob, 1e18);      // 转 1 枚 → alice 成为 bob 上级
        assertEq(MlmTierMod(payable(m)).referrer(bob), alice, "bound");
        uint256 before = alice.balance;
        buy(m, bob, 1 ether);
        assertEq(alice.balance - before, 0.01 ether, "tier 1%");
    }

    function test_transferTooSmallIgnored() public {
        address m = proxy(address(new MlmTierMod()));
        xfer(m, alice, bob, 1e17);      // 0.1 枚，不够
        assertEq(MlmTierMod(payable(m)).referrer(bob), address(0), "not bound");
    }

    function test_transferCannotHijackBuyer() public {
        address m = proxy(address(new MlmThreeMod()));
        tax(m, 1 ether);
        buy(m, bob, 0.02 ether);        // bob 已买过
        xfer(m, alice, bob, 5e18);
        assertEq(MlmThreeMod(payable(m)).referrer(bob), address(0), "no hijack");
    }

    function test_refRank() public {
        address m = proxy(address(new RefRankMod()));
        tax(m, 1 ether);
        xfer(m, alice, bob, 1e18);
        xfer(m, alice, carol, 1e18);
        buy(m, bob, 0.1 ether);
        buy(m, carol, 0.1 ether);       // alice 直推 2 人，第一名
        uint256 before = alice.balance;
        vm.warp(8 days);        // V2.1：周期滚动，7 天后才结算
        grad(m, address(0));
        assertEq(alice.balance - before, 0.4 ether, "rank 40%");
    }

    function test_teamGradBonus() public {
        address m = proxy(address(new TeamGradBonusMod()));
        tax(m, 1 ether);
        xfer(m, alice, bob, 1e18);      // alice -> bob
        xfer(m, bob, carol, 1e18);      // bob -> carol
        buy(m, carol, 1 ether);         // 业绩：bob 1, alice 1
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        vm.warp(8 days);        // V2.1：周期滚动
        grad(m, address(0));
        assertEq(bob.balance - b0, 0.5 ether, "team 50%");
        assertEq(alice.balance - a0, 0.3 ether, "team 30%");
    }
}
