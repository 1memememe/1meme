// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {SecondChanceMod} from "../kit/mod_secondChance.sol";
import {FirstAndLastMod} from "../kit/mod_firstAndLast.sol";
import {SpreadLoverMod} from "../kit/mod_spreadLover.sol";
import {BigSpenderMod} from "../kit/mod_bigSpender.sol";
import {SurvivorMod} from "../kit/mod_survivor.sol";
import {MinuteLuckMod} from "../kit/mod_minuteLuck.sol";

contract NewMods10Test is Test {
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

    function test_secondChance() public {
        address m = proxy(address(new SecondChanceMod()), "");
        buy(m, alice, 100, 0);
        sell(m, alice, 100, 0);
        buy(m, alice, 100, 0);      // 重新买入
        buy(m, bob, 100, 0);        // 从未卖过
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "second chance");
    }

    function test_firstAndLast() public {
        address m = proxy(address(new FirstAndLastMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "first half");
        assertEq(bob.balance - b0, 0.2 ether, "last half");
    }

    function test_spreadLover() public {
        address m = proxy(address(new SpreadLoverMod()), "");
        buy(m, alice, 100, 0); sell(m, alice, 50, 0);
        buy(m, alice, 100, 0); sell(m, alice, 50, 0);   // 买卖各 2 次
        buy(m, bob, 100, 0); sell(m, bob, 50, 0);       // 各 1 次
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "spread lover only");
    }

    function test_bigSpender() public {
        address m = proxy(address(new BigSpenderMod()), "");
        buy(m, alice, 100, 0.1 ether);
        buy(m, bob, 100, 0.5 ether);   // bob 花最多
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "big spender wins");
    }

    function test_survivor() public {
        address m = proxy(address(new SurvivorMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);
        sell(m, bob, 80, 0);           // bob 剩 20 < 50
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "survivor only");
    }

    function test_minuteLuck() public {
        address m = proxy(address(new MinuteLuckMod()), abi.encode(uint256(30)));
        vm.warp(30 * 60);   // 00:30
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "minute luck");
    }
}
