// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {DoubleSixMod} from "../kit/mod_doubleSix.sol";
import {NineTailMod} from "../kit/mod_nineTail.sol";
import {ZeroNineMod} from "../kit/mod_zeroNine.sol";
import {MonthStartMod} from "../kit/mod_monthStart.sol";
import {SellStreakMod} from "../kit/mod_sellStreak.sol";
import {MagicNumber3Mod} from "../kit/mod_magicNumber3.sol";

contract NewMods34Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);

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

    function test_doubleSix() public {
        address m = proxy(address(new DoubleSixMod()), "");
        buy(m, alice, 100, 6666);   // 末两位 66
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "double six");
    }

    function test_nineTail() public {
        address m = proxy(address(new NineTailMod()), "");
        buy(m, alice, 100, 999);   // 末位 9
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "nine tail");
    }

    function test_zeroNine() public {
        address m = proxy(address(new ZeroNineMod()), "");
        buy(m, alice, 100, 90);   // 末位 0
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "zero nine");
    }

    function test_monthStart() public {
        address m = proxy(address(new MonthStartMod()), "");
        vm.warp(2 * 86400);   // 1970-01-03
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "month start");
    }

    function test_sellStreak() public {
        address m = proxy(address(new SellStreakMod()), abi.encode(uint256(3)));
        sell(m, alice, 1, 0);
        sell(m, alice, 1, 0);
        sell(m, alice, 1, 0);   // 连卖 3 笔
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "sell streak");
    }

    function test_magicNumber3() public {
        address m = proxy(address(new MagicNumber3Mod()), "");
        buy(m, alice, 100, 252);   // 回文且中间最大
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "magic 3");
    }
}
