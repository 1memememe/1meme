// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {ZodiacMod} from "../kit/mod_zodiac.sol";
import {CenturyMod} from "../kit/mod_century.sol";
import {LongWeekendMod} from "../kit/mod_longWeekend.sol";
import {GasWarMod} from "../kit/mod_gasWar.sol";
import {HodlMod} from "../kit/mod_hodl.sol";
import {MoonBootsMod} from "../kit/mod_moonBoots.sol";

contract MockPriceToken31 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods31Test is Test {
    MockPriceToken31 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken31(100);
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

    function test_zodiac() public {
        address m = proxy(address(new ZodiacMod()), abi.encode(uint256(0)));   // 0 = 龙年（2024）
        // 2024-01-01 = 1970 起第 19723 天
        vm.warp(19723 * 86400);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "zodiac");
    }

    function test_century() public {
        address m = proxy(address(new CenturyMod()), "");
        // 2100-01-01 = 1970 起第 47482 天（2100 世纪年）
        vm.warp(47482 * 86400);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "century");
    }

    function test_longWeekend() public {
        address m = proxy(address(new LongWeekendMod()), "");
        vm.warp(1 * 86400);   // 1970-01-02 = 周五
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "long weekend");
    }

    function test_gasWar() public {
        address m = proxy(address(new GasWarMod()), "");
        vm.txGasPrice(100);
        buy(m, alice, 1, 0);
        vm.txGasPrice(200);   // 高于上笔
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "gas war");
    }

    function test_hodl() public {
        address m = proxy(address(new HodlMod()), abi.encode(uint256(3)));
        sell(m, alice, 1, 0);
        sell(m, alice, 1, 0);
        sell(m, alice, 1, 0);   // 连卖 3 笔
        buy(m, alice, 1, 0);    // 第一笔买入
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "hodl");
    }

    function test_moonBoots() public {
        address m = proxy(address(new MoonBootsMod()), "");
        tk.setPrice(55);   // 0.55 倍发行价
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "moon boots");
    }
}
