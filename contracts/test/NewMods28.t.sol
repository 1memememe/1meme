// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {FirstSellMod} from "../kit/mod_firstSell.sol";
import {MidnightMod} from "../kit/mod_midnight.sol";
import {DateSumMod} from "../kit/mod_dateSum.sol";
import {ChristmasMod} from "../kit/mod_christmas.sol";
import {AnniversaryMod} from "../kit/mod_anniversary.sol";
import {MonthEndMod} from "../kit/mod_monthEnd.sol";

contract NewMods28Test is Test {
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

    function test_firstSell() public {
        address m = proxy(address(new FirstSellMod()), "");
        sell(m, alice, 50, 0);   // 首卖
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "first sell");
    }

    function test_midnight() public {
        address m = proxy(address(new MidnightMod()), "");
        vm.warp(86400 - 30);   // 23:59:30
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "midnight");
    }

    function test_dateSum() public {
        address m = proxy(address(new DateSumMod()), abi.encode(uint256(8)));
        // 1 月 7 日：月+日 = 8
        vm.warp(6 * 86400);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "date sum");
    }

    function test_christmas() public {
        address m = proxy(address(new ChristmasMod()), "");
        // 2023-12-25 = 1970 起第 19716 天
        vm.warp(19716 * 86400);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "christmas");
    }

    function test_anniversary() public {
        address m = proxy(address(new AnniversaryMod()), abi.encode(uint256(30)));
        vm.warp(31 days);
        buy(m, alice, 100, 0);   // 满月后第一笔
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "anniversary");
    }

    function test_monthEnd() public {
        address m = proxy(address(new MonthEndMod()), "");
        vm.warp(30 * 86400);   // 1970-01-31 是 1 月最后一天
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "month end");
    }
}
