// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {FirstHourMod} from "../kit/mod_firstHour.sol";
import {NewHighRainMod} from "../kit/mod_newHighRain.sol";
import {SmallBuyerCareMod} from "../kit/mod_smallBuyerCare.sol";
import {ComebackMod} from "../kit/mod_comeback.sol";
import {PodiumMod} from "../kit/mod_podium.sol";
import {GameNightMod} from "../kit/mod_gameNight.sol";

contract MockPriceToken7 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods7Test is Test {
    MockPriceToken7 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        tk = new MockPriceToken7(6250000000);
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

    function test_firstHour() public {
        address m = proxy(address(new FirstHourMod()), "");
        vm.warp(block.timestamp + 1800);   // 首小时（init 时间 + 30 分钟）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "first hour refund");
    }

    function test_newHighRain() public {
        address m = proxy(address(new NewHighRainMod()), "");
        buy(m, alice, 100, 0);
        tax(m, 0.2 ether);
        tk.setPrice(7000000000);   // 新高
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);     // 触发红包雨（简化：退给触发者）
        assertEq(alice.balance - before, 0.2 ether, "rain to trigger");
    }

    function test_smallBuyerCare() public {
        address m = proxy(address(new SmallBuyerCareMod()), abi.encode(uint256(0.01 ether), uint256(2)));
        buy(m, alice, 100, 0.005 ether);   // 小额 1
        buy(m, bob, 100, 0.005 ether);     // 小额 2 → 触发
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "care to 2nd small buyer");
    }

    function test_comeback() public {
        address m = proxy(address(new ComebackMod()), abi.encode(uint256(7)));
        buy(m, alice, 100, 0);
        sell(m, alice, 100, 0);            // 记录卖出时间
        vm.warp(block.timestamp + 8 days); // 超过 7 天
        buy(m, alice, 100, 0);             // 回归
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "comeback refund");
    }

    function test_podium() public {
        address m = proxy(address(new PodiumMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);
        buy(m, carol, 100, 0);
        tax(m, 1 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        uint256 c0 = carol.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.5 ether, "gold 50%");
        assertEq(bob.balance - b0, 0.3 ether, "silver 30%");
        assertEq(carol.balance - c0, 0.2 ether, "bronze 20%");
    }

    function test_gameNight() public {
        address m = proxy(address(new GameNightMod()), "");
        // 周五 = 1970-01-02（days=1 → (1+4)%7 = 5）
        vm.warp(1 * 86400 + 21 * 3600);   // 周五 21:00
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "game night refund");
    }
}
