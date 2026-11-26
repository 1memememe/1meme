// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {TripleThreeMod} from "../kit/mod_tripleThree.sol";
import {FiveFiveMod} from "../kit/mod_fiveFive.sol";
import {NineNine2Mod} from "../kit/mod_nineNine2.sol";
import {TwelveTwelveMod} from "../kit/mod_twelveTwelve.sol";
import {HourTenMod} from "../kit/mod_hourTen.sol";
import {HexDMod} from "../kit/mod_hexD.sol";

contract NewMods48Test is Test {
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
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_tripleThree() public {
        address m = proxy(address(new TripleThreeMod()), "");
        buy(m, alice, 100, 333);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple three");
    }

    function test_fiveFive() public {
        address m = proxy(address(new FiveFiveMod()), "");
        buy(m, alice, 100, 155);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "five five");
    }

    function test_nineNine2() public {
        address m = proxy(address(new NineNine2Mod()), "");
        buy(m, alice, 100, 999);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "nine nine nine");
    }

    function test_twelveTwelve() public {
        address m = proxy(address(new TwelveTwelveMod()), "");
        buy(m, alice, 100, 112);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "twelve");
    }

    function test_hourTen() public {
        address m = proxy(address(new HourTenMod()), "");
        vm.warp(10 * 3600);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "hour ten");
    }

    function test_hexD() public {
        address m = proxy(address(new HexDMod()), "");
        buy(m, alice, 100, 0x1D);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex D");
    }
}
