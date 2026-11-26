// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {EvenSumMod} from "../kit/mod_evenSum.sol";
import {LuckyClockMod} from "../kit/mod_luckyClock.sol";
import {PriceGoldMod} from "../kit/mod_priceGold.sol";
import {ThreeConsecMod} from "../kit/mod_threeConsec.sol";
import {GapBuyMod} from "../kit/mod_gapBuy.sol";
import {RoundTrip3Mod} from "../kit/mod_roundTrip3.sol";

contract MockPriceToken37 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods37Test is Test {
    MockPriceToken37 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken37(100);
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_evenSum() public {
        address m = proxy(address(new EvenSumMod()), "");
        vm.roll(200);   // 数字和 2 偶数
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "even sum");
    }

    function test_luckyClock() public {
        address m = proxy(address(new LuckyClockMod()), "");
        vm.roll(102);   // 区块末位 2
        vm.warp(2 * 3600);   // UTC 2 点，小时末位 2
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "lucky clock");
    }

    function test_priceGold() public {
        address m = proxy(address(new PriceGoldMod()), "");
        tk.setPrice(115);   // 1.15 倍
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price gold");
    }

    function test_threeConsec() public {
        address m = proxy(address(new ThreeConsecMod()), "");
        buy(m, alice, 1, 101);
        buy(m, alice, 1, 102);
        buy(m, alice, 1, 103);   // 三连顺
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "three consec");
    }

    function test_gapBuy() public {
        address m = proxy(address(new GapBuyMod()), abi.encode(uint256(5)));
        vm.roll(100);
        buy(m, alice, 1, 0);
        vm.roll(103);   // 间隔 3 ≤ 5
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "gap buy");
    }

    function test_roundTrip3() public {
        address m = proxy(address(new RoundTrip3Mod()), "");
        for (uint256 i = 0; i < 3; i++) buy(m, alice, 1, 0);
        for (uint256 i = 0; i < 3; i++) sell(m, alice, 1, 0);
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "round trip 3");
    }
}
