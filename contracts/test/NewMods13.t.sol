// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {GoldenCrossMod} from "../kit/mod_goldenCross.sol";
import {HalfLossMod} from "../kit/mod_halfLoss.sol";
import {SpreadProfitMod} from "../kit/mod_spreadProfit.sol";
import {WhaleCapMod} from "../kit/mod_whaleCap.sol";
import {BlockTwinsMod} from "../kit/mod_blockTwins.sol";
import {LuckyAmountMod} from "../kit/mod_luckyAmount.sol";

contract MockPriceToken13 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods13Test is Test {
    MockPriceToken13 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        tk = new MockPriceToken13(6250000000);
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

    function test_goldenCross() public {
        address m = proxy(address(new GoldenCrossMod()), abi.encode(uint256(5000))); // +50%
        tk.setPrice(9375000000);   // 6.25e9 * 1.5 = 9.375e9
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "golden cross");
    }

    function test_halfLoss() public {
        address m = proxy(address(new HalfLossMod()), "");
        tk.setPrice(3125000000);   // 发行价一半
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "half loss guard");
    }

    function test_spreadProfit() public {
        address m = proxy(address(new SpreadProfitMod()), "");
        buy(m, alice, 100, 0.1 ether);
        sell(m, alice, 100, 0.3 ether);   // 净赚 0.2
        buy(m, bob, 100, 0.5 ether);      // 净 -0.5
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "only profit maker");
    }

    function test_whaleCap() public {
        address m = proxy(address(new WhaleCapMod()), "");
        buy(m, alice, 100, 0.1 ether);
        buy(m, bob, 100, 0.3 ether);
        buy(m, carol, 100, 0.2 ether);
        tax(m, 1 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        uint256 c0 = carol.balance;
        grad(m);
        assertEq(bob.balance - b0, 0.5 ether, "top1 50%");
        assertEq(carol.balance - c0, 0.3 ether, "top2 30%");
        assertEq(alice.balance - a0, 0.2 ether, "top3 20%");
    }

    function test_blockTwins() public {
        address m = proxy(address(new BlockTwinsMod()), "");
        vm.roll(100);
        buy(m, alice, 100, 0);
        vm.roll(101);   // 连续块
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "block twins");
    }

    function test_luckyAmount() public {
        address m = proxy(address(new LuckyAmountMod()), abi.encode(uint256(0.01 ether), uint256(0.05 ether)));
        buy(m, alice, 100, 0.02 ether);   // 区间内
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky range");
    }
}
