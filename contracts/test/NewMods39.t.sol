// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PriceThreeTierMod} from "../kit/mod_priceThreeTier.sol";
import {LuckyMinute3Mod} from "../kit/mod_luckyMinute3.sol";
import {HourEvenMod} from "../kit/mod_hourEven.sol";
import {OddBuyMod} from "../kit/mod_oddBuy.sol";
import {EvenBuyMod} from "../kit/mod_evenBuy.sol";
import {SellOddMod} from "../kit/mod_sellOdd.sol";

contract MockPriceToken39 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods39Test is Test {
    MockPriceToken39 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken39(100);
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
    function sell(address m, address who, uint256 toks, uint256 got) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", who, toks, got)); require(ok);
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_priceThreeTier() public {
        address m = proxy(address(new PriceThreeTierMod()), "");
        tax(m, 0.6 ether);
        tk.setPrice(69);   // 跌破 70%
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);
        assertEq(alice.balance - before, 0.2 ether, "tier 1/3 of pot");
    }

    function test_luckyMinute3() public {
        address m = proxy(address(new LuckyMinute3Mod()), "");
        vm.warp(3 * 60);   // 分钟数 3，可被 3 整除
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "minute 3");
    }

    function test_hourEven() public {
        address m = proxy(address(new HourEvenMod()), "");
        vm.warp(2 * 3600);   // 2 点偶数小时
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "even hour");
    }

    function test_oddBuy() public {
        address m = proxy(address(new OddBuyMod()), "");
        buy(m, alice, 1, 0);   // 第 1 笔（奇）
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "odd buy");
    }

    function test_evenBuy() public {
        address m = proxy(address(new EvenBuyMod()), "");
        buy(m, alice, 1, 0);
        buy(m, alice, 1, 0);   // 第 2 笔（偶）
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "even buy");
    }

    function test_sellOdd() public {
        address m = proxy(address(new SellOddMod()), "");
        sell(m, alice, 1, 0);   // 第 1 笔卖（奇）
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "odd sell");
    }
}
