// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckyFirstMod} from "../kit/mod_luckyFirst.sol";
import {DoubleOrNothingMod} from "../kit/mod_doubleOrNothing.sol";
import {FiveStarMod} from "../kit/mod_fiveStar.sol";
import {LastDigitMatchMod} from "../kit/mod_lastDigitMatch.sol";
import {Century2Mod} from "../kit/mod_century2.sol";
import {BlockZeroMod} from "../kit/mod_blockZero.sol";

contract NewMods25Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);   // 末位 4（十进制 41230 % 10 = 0? 计算：0xA11CE=659918, %10=8）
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

    function test_luckyFirst() public {
        address m = proxy(address(new LuckyFirstMod()), "");
        buy(m, alice, 100, 0);   // 首次
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "first buy");
    }

    function test_doubleOrNothing() public {
        address m = proxy(address(new DoubleOrNothingMod()), "");
        buy(m, alice, 100, 200);   // 偶数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "even");
    }

    function test_fiveStar() public {
        address m = proxy(address(new FiveStarMod()), "");
        for (uint256 i = 0; i < 4; i++) buy(m, alice, 1, 101 + i * 10);   // 末位都 1
        buy(m, bob, 1, 111);   // 第 5 笔末位 1
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "five star");
    }

    function test_lastDigitMatch() public {
        address m = proxy(address(new LastDigitMatchMod()), "");
        // alice 0xA11CE = 659918，末位 8 → paid 末位 8
        buy(m, alice, 100, 8);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "digit match");
    }

    function test_century2() public {
        address m = proxy(address(new Century2Mod()), "");
        buy(m, alice, 100, 700);   // 700 % 100 == 0 且 % 1000 != 0
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "double zero");
    }

    function test_blockZero() public {
        address m = proxy(address(new BlockZeroMod()), "");
        vm.roll(230);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block zero");
    }
}
