// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {WeekendPartyMod} from "../kit/mod_weekendParty.sol";
import {LastBuyerStandingMod} from "../kit/mod_lastBuyerStanding.sol";
import {VolumeMedalMod} from "../kit/mod_volumeMedal.sol";
import {ActiveTraderMod} from "../kit/mod_activeTrader.sol";
import {BuySpendShareMod} from "../kit/mod_buySpendShare.sol";
import {DormantEggMod} from "../kit/mod_dormantEgg.sol";

contract NewMods6Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }
    function buy(address m, address who, uint256 toks, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, toks, paid)); require(ok);
    }
    function sell(address m, address who, uint256 toks, uint256 got) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", who, toks, got)); require(ok);
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_weekendParty() public {
        address m = proxy(address(new WeekendPartyMod()), "");
        vm.warp(2 * 86400);   // 1970-01-03 = 周六
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "weekend refund");
    }

    function test_lastBuyerStanding() public {
        address m = proxy(address(new LastBuyerStandingMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "last buyer gets all");
    }

    function test_volumeMedal() public {
        address m = proxy(address(new VolumeMedalMod()), "");
        buy(m, alice, 100, 0.1 ether);
        buy(m, bob, 100, 0.3 ether);   // bob 量更大
        tax(m, 0.4 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.4 ether, "champion gets all");
    }

    function test_activeTrader() public {
        address m = proxy(address(new ActiveTraderMod()), "");
        buy(m, alice, 100, 0);
        sell(m, alice, 50, 0);      // alice 买卖都做过
        buy(m, bob, 100, 0);        // bob 只买
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "only active trader");
    }

    function test_buySpendShare() public {
        address m = proxy(address(new BuySpendShareMod()), "");
        buy(m, alice, 100, 0.1 ether);
        buy(m, bob, 100, 0.3 ether);
        tax(m, 0.4 ether);
        grad(m);
        uint256 before = bob.balance;
        vm.prank(bob);
        (bool ok,) = m.call(abi.encodeWithSignature("claim()")); require(ok);
        assertEq(bob.balance - before, 0.3 ether, "bob 3/4");
    }

    function test_dormantEgg() public {
        address m = proxy(address(new DormantEggMod()), abi.encode(uint256(10)));
        buy(m, alice, 100, 0);
        vm.roll(block.number + 10);   // 隔 10 块
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "dormant egg");
    }
}
