// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BlockPaliMod} from "../kit/mod_blockPali.sol";
import {SameTail2Mod} from "../kit/mod_sameTail2.sol";
import {DoubleDragonMod} from "../kit/mod_doubleDragon.sol";
import {ClockStrikeMod} from "../kit/mod_clockStrike.sol";
import {EclipseMod} from "../kit/mod_eclipse.sol";
import {LeapYearMod} from "../kit/mod_leapYear.sol";

contract MockPriceToken22 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
}

contract NewMods22Test is Test {
    MockPriceToken22 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken22(6250000011);   // 末两位 11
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

    function test_blockPali() public {
        address m = proxy(address(new BlockPaliMod()), "");
        vm.roll(121);   // 121 回文
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block palindrome");
    }

    function test_sameTail2() public {
        address m = proxy(address(new SameTail2Mod()), "");
        buy(m, alice, 100, 1111);   // 末两位 11 == 发行价末两位
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "same tail");
    }

    function test_doubleDragon() public {
        address m = proxy(address(new DoubleDragonMod()), "");
        // alice 末位 E(14)%10=4, bob 末位 B(11)%10=1 → 找两个同尾地址
        address a2 = address(0xA11C4);   // 末位 4，与 alice 同尾
        vm.deal(a2, 1 ether);
        buy(m, alice, 1, 0);
        buy(m, a2, 1, 0);   // 同尾
        uint256 before = a2.balance;
        tax(m, 0.2 ether);
        assertEq(a2.balance - before, 0.2 ether, "double dragon");
    }

    function test_clockStrike() public {
        address m = proxy(address(new ClockStrikeMod()), "");
        vm.warp(3600 * 5 + 30);   // 05:00:30（整点后 30 秒）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "clock strike");
    }

    function test_eclipse() public {
        address m = proxy(address(new EclipseMod()), "");
        uint256 base = 1672963200;
        uint256 cycle = 29.5 days;
        vm.warp(base + 1);   // 相位 1 秒 < 2%
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "eclipse");
    }

    function test_leapYear() public {
        address m = proxy(address(new LeapYearMod()), "");
        // 2024-02-29 = 1970 起第 19782 天（2024 闰年，2 月 29 是第 60 天 → a=59）
        vm.warp(19782 * 86400);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "leap year");
    }
}
