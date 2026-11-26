// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {FourSeasonMod} from "../kit/mod_fourSeason.sol";
import {LuckyTime2Mod} from "../kit/mod_luckyTime2.sol";
import {BlockEightMod} from "../kit/mod_blockEight.sol";
import {BuyFiveMod} from "../kit/mod_buyFive.sol";
import {EvenOddSumMod} from "../kit/mod_evenOddSum.sol";
import {PriceFive2Mod} from "../kit/mod_priceFive2.sol";

contract MockPriceToken42 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods42Test is Test {
    MockPriceToken42 tk;
    address token;
    address alice = address(0xA11CE);   // 末位 8（659918）

    function setUp() public {
        tk = new MockPriceToken42(100);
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

    function test_fourSeason() public {
        address m = proxy(address(new FourSeasonMod()), "");
        vm.warp(32 * 86400);   // 2 月（季度中月）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "four season");
    }

    function test_luckyTime2() public {
        address m = proxy(address(new LuckyTime2Mod()), "");
        vm.warp(11 * 3600 + 1 * 60);   // 11:01，小时末位 1 == 分钟末位 1
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "time pair");
    }

    function test_blockEight() public {
        address m = proxy(address(new BlockEightMod()), "");
        vm.roll(108);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block eight");
    }

    function test_buyFive() public {
        address m = proxy(address(new BuyFiveMod()), "");
        for (uint256 i = 0; i < 4; i++) buy(m, alice, 1, 0);
        buy(m, alice, 1, 0);   // 第 5 笔
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "buy five");
    }

    function test_evenOddSum() public {
        address m = proxy(address(new EvenOddSumMod()), "");
        buy(m, alice, 100, 100);   // 金额末位 0 + 地址末位 8 = 8 偶数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "even odd sum");
    }

    function test_priceFive2() public {
        address m = proxy(address(new PriceFive2Mod()), "");
        tk.setPrice(105);   // 末位 5
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price five");
    }
}
