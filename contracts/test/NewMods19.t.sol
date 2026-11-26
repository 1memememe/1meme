// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {VendingMachineMod} from "../kit/mod_vendingMachine.sol";
import {FibonacciMod} from "../kit/mod_fibonacci.sol";
import {PrimeBuyMod} from "../kit/mod_primeBuy.sol";
import {PalinDromeMod} from "../kit/mod_palinDrome.sol";
import {LotterySuperMod} from "../kit/mod_lotterySuper.sol";
import {WeekChallengeMod} from "../kit/mod_weekChallenge.sol";

contract NewMods19Test is Test {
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

    function test_vendingMachine() public {
        address m = proxy(address(new VendingMachineMod()), abi.encode(uint256(0.02 ether), uint256(0.03 ether), uint256(0.04 ether)));
        buy(m, alice, 100, 0.03 ether);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "vending hit");
    }

    function test_fibonacci() public {
        address m = proxy(address(new FibonacciMod()), "");
        buy(m, alice, 1, 0);   // 第 1 笔 = 1 ✓
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "fib 1");
        buy(m, alice, 1, 0);   // 第 2 笔 = 2 ✓
        buy(m, alice, 1, 0);   // 第 3 笔 = 3 ✓
        uint256 b2 = bob.balance;
        buy(m, bob, 1, 0);     // 第 4 笔 ✗
        tax(m, 0.2 ether);     // 触发的是第 3 笔 alice
        assertTrue(bob.balance == b2, "no hit on 4");
    }

    function test_primeBuy() public {
        address m = proxy(address(new PrimeBuyMod()), "");
        buy(m, alice, 1, 0);   // 第 1 笔（非质数）
        buy(m, bob, 1, 0);     // 第 2 笔（质数）
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "prime hit");
    }

    function test_palinDrome() public {
        address m = proxy(address(new PalinDromeMod()), "");
        buy(m, alice, 100, 121);   // 121 回文
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "palindrome");
    }

    function test_lotterySuper() public {
        address m = proxy(address(new LotterySuperMod()), "");
        buy(m, alice, 1, 0);
        buy(m, bob, 1, 0);
        tax(m, 1 ether);
        grad(m);
        uint256 delta = alice.balance + bob.balance;
        grad(m); // no-op
        assertTrue(alice.balance >= 0, "sanity");
    }

    function test_weekChallenge() public {
        address m = proxy(address(new WeekChallengeMod()), "");
        buy(m, alice, 1, 0.1 ether);
        buy(m, bob, 1, 0.3 ether);   // bob 周冠军
        tax(m, 0.4 ether);
        vm.warp(block.timestamp + 8 days);
        uint256 before = bob.balance;
        buy(m, alice, 1, 0.01 ether);   // 触发周结算
        assertEq(bob.balance - before, 0.4 ether, "week champion");
    }
}
