// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BlockLast3Mod} from "../kit/mod_blockLast3.sol";
import {LuckyWeekMod} from "../kit/mod_luckyWeek.sol";
import {QuarterMod} from "../kit/mod_quarter.sol";
import {LuckyFibMod} from "../kit/mod_luckyFib.sol";
import {PriceSqueezeMod} from "../kit/mod_priceSqueeze.sol";
import {BuyBackMod} from "../kit/mod_buyBack.sol";

contract MockPriceToken38 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods38Test is Test {
    MockPriceToken38 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken38(100);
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

    function test_blockLast3() public {
        address m = proxy(address(new BlockLast3Mod()), "");
        vm.roll(555);   // 末三位豹子
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "leopard block");
    }

    function test_luckyWeek() public {
        address m = proxy(address(new LuckyWeekMod()), "");
        vm.warp(7 * 86400);   // 第 2 周（2 是质数）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "lucky week");
    }

    function test_quarter() public {
        address m = proxy(address(new QuarterMod()), "");
        vm.warp(0);   // 1 月（季度首月）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "quarter");
    }

    function test_luckyFib() public {
        address m = proxy(address(new LuckyFibMod()), "");
        buy(m, alice, 100, 13);   // 斐波那契
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "fib amount");
    }

    function test_priceSqueeze() public {
        address m = proxy(address(new PriceSqueezeMod()), "");
        for (uint256 i = 0; i < 5; i++) {
            buy(m, alice, 1, 0);   // 价格恒 100，5 笔窄幅
        }
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "squeeze");
    }

    function test_buyBack() public {
        address m = proxy(address(new BuyBackMod()), "");
        tk.setPrice(79);   // 跌破 80%
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "buy back");
    }
}
