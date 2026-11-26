// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {SeasonSpringMod} from "../kit/mod_seasonSpring.sol";
import {PrimeAmountMod} from "../kit/mod_primeAmount.sol";
import {PowerOfTwoMod} from "../kit/mod_powerOfTwo.sol";
import {PerfectSquareMod} from "../kit/mod_perfectSquare.sol";
import {TripleSameMod} from "../kit/mod_tripleSame.sol";
import {StraightFlushMod} from "../kit/mod_straightFlush.sol";

contract NewMods29Test is Test {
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
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_seasonSpring() public {
        address m = proxy(address(new SeasonSpringMod()), "");
        vm.warp(60 * 86400);   // 1970-03-02（3 月）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "spring");
    }

    function test_primeAmount() public {
        address m = proxy(address(new PrimeAmountMod()), "");
        buy(m, alice, 100, 17);   // 质数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "prime amount");
    }

    function test_powerOfTwo() public {
        address m = proxy(address(new PowerOfTwoMod()), "");
        buy(m, alice, 100, 256);   // 2^8
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "power of two");
    }

    function test_perfectSquare() public {
        address m = proxy(address(new PerfectSquareMod()), "");
        buy(m, alice, 100, 144);   // 12^2
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "square");
    }

    function test_tripleSame() public {
        address m = proxy(address(new TripleSameMod()), "");
        buy(m, alice, 1, 500);
        buy(m, alice, 1, 500);
        buy(m, bob, 1, 500);   // 三条
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "triple same");
    }

    function test_straightFlush() public {
        address m = proxy(address(new StraightFlushMod()), "");
        buy(m, alice, 1, 101);   // 尾 1
        buy(m, alice, 1, 102);   // 尾 2
        buy(m, alice, 1, 103);   // 尾 3
        buy(m, alice, 1, 104);   // 尾 4
        buy(m, bob, 1, 105);     // 尾 5
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "straight flush");
    }
}
