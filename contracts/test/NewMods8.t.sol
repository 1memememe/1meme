// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {ReBuyBonusMod} from "../kit/mod_reBuyBonus.sol";
import {ThreeStarMod} from "../kit/mod_threeStar.sol";
import {ExitBonusMod} from "../kit/mod_exitBonus.sol";
import {Friday13Mod} from "../kit/mod_friday13.sol";
import {GreenCandleMod} from "../kit/mod_greenCandle.sol";
import {RedCandleMod} from "../kit/mod_redCandle.sol";

contract MockPriceToken8 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods8Test is Test {
    MockPriceToken8 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        tk = new MockPriceToken8(6250000000);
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

    function test_reBuyBonus() public {
        address m = proxy(address(new ReBuyBonusMod()), abi.encode(uint256(2)));
        buy(m, alice, 100, 0);
        buy(m, alice, 100, 0);   // 第 2 次
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "rebuy refund");
    }

    function test_threeStar() public {
        address m = proxy(address(new ThreeStarMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);
        buy(m, carol, 100, 0);   // 三星连珠
        uint256 before = carol.balance;
        tax(m, 0.2 ether);
        assertEq(carol.balance - before, 0.2 ether, "third star");
    }

    function test_exitBonus() public {
        address m = proxy(address(new ExitBonusMod()), abi.encode(uint256(1000))); // 10%
        tax(m, 0.2 ether);
        uint256 before = alice.balance;
        sell(m, alice, 50, 0);
        assertEq(alice.balance - before, 0.02 ether, "exit bonus 10%");
    }

    function test_friday13() public {
        address m = proxy(address(new Friday13Mod()), "");
        // 2023-10-13 是周五（days = 19756?）用 2023-01-13（周五）: 19358 天
        vm.warp(19370 * 86400);   // 2023-01-13（周五）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "friday 13 refund");
    }

    function test_greenCandle() public {
        address m = proxy(address(new GreenCandleMod()), abi.encode(uint256(3)));
        buy(m, alice, 100, 0); tk.setPrice(6300000000);
        buy(m, alice, 100, 0); tk.setPrice(6350000000);
        buy(m, bob, 100, 0);                 // 连续 3 笔上涨
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "green candle");
    }

    function test_redCandle() public {
        address m = proxy(address(new RedCandleMod()), abi.encode(uint256(3)));
        buy(m, alice, 100, 0); tk.setPrice(6000000000);
        buy(m, alice, 100, 0); tk.setPrice(5900000000);
        buy(m, bob, 100, 0);                 // 连续 3 笔下跌
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "red candle");
    }
}
