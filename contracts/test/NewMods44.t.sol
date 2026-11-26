// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {TripleFlatMod} from "../kit/mod_tripleFlat.sol";
import {HexNineMod} from "../kit/mod_hexNine.sol";
import {LuckyTwoMod} from "../kit/mod_luckyTwo.sol";
import {BlockThreeMod} from "../kit/mod_blockThree.sol";
import {MidMonth2Mod} from "../kit/mod_midMonth2.sol";
import {HourNineMod} from "../kit/mod_hourNine.sol";

contract MockPriceToken44 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
}

contract NewMods44Test is Test {
    MockPriceToken44 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken44(100);
        token = address(tk);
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

    function test_tripleFlat() public {
        address m = proxy(address(new TripleFlatMod()), "");
        for (uint256 i = 0; i < 3; i++) buy(m, alice, 1, 0);   // 价格恒 100 三连
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "triple flat");
    }

    function test_hexNine() public {
        address m = proxy(address(new HexNineMod()), "");
        buy(m, alice, 100, 0x19);   // hex 含 9
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex 9");
    }

    function test_luckyTwo() public {
        address m = proxy(address(new LuckyTwoMod()), "");
        buy(m, alice, 100, 122);   // 末两位 22
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky two");
    }

    function test_blockThree() public {
        address m = proxy(address(new BlockThreeMod()), "");
        vm.roll(103);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block three");
    }

    function test_midMonth2() public {
        address m = proxy(address(new MidMonth2Mod()), "");
        vm.warp(13 * 86400);   // 1970-01-14
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "mid month");
    }

    function test_hourNine() public {
        address m = proxy(address(new HourNineMod()), "");
        vm.warp(9 * 3600);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "hour nine");
    }
}
