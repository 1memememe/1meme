// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {Unlucky13Mod} from "../kit/mod_unlucky13.sol";
import {PaydayMod} from "../kit/mod_payday.sol";
import {MillenniumMod} from "../kit/mod_millennium.sol";
import {HexLetterMod} from "../kit/mod_hexLetter.sol";
import {ZeroTailMod} from "../kit/mod_zeroTail.sol";
import {RoundHundredMod} from "../kit/mod_roundHundred.sol";

contract NewMods23Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address letterAddr = address(0xABCDF);   // 末位 F = 15（字母）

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

    function test_unlucky13() public {
        address m = proxy(address(new Unlucky13Mod()), "");
        vm.warp(12 * 86400);   // 1970-01-13
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "day 13");
    }

    function test_payday() public {
        address m = proxy(address(new PaydayMod()), "");
        vm.warp(0);   // 1970-01-01
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "payday");
    }

    function test_millennium() public {
        address m = proxy(address(new MillenniumMod()), "");
        vm.roll(3000);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "millennium");
    }

    function test_hexLetter() public {
        address m = proxy(address(new HexLetterMod()), "");
        vm.deal(letterAddr, 1 ether);
        buy(m, letterAddr, 100, 0);
        uint256 before = letterAddr.balance;
        tax(m, 0.2 ether);
        assertEq(letterAddr.balance - before, 0.2 ether, "hex letter");
    }

    function test_zeroTail() public {
        address m = proxy(address(new ZeroTailMod()), "");
        buy(m, alice, 100, 1000);   // 末位 0
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "zero tail");
    }

    function test_roundHundred() public {
        address m = proxy(address(new RoundHundredMod()), "");
        buy(m, alice, 100, 700);   // 700 % 100 == 0
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "round hundred");
    }
}
