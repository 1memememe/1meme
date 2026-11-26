// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BuyCountShareMod} from "../kit/mod_buyCountShare.sol";
import {LuckyDiceMod} from "../kit/mod_luckyDice.sol";
import {MoonBagMod} from "../kit/mod_moonBag.sol";
import {PanicButtonMod} from "../kit/mod_panicButton.sol";
import {StakingTicketMod} from "../kit/mod_stakingTicket.sol";
import {NightOwlMod} from "../kit/mod_nightOwl.sol";

contract MockPriceToken5 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods5Test is Test {
    MockPriceToken5 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken5(6250000000);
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_buyCountShare() public {
        address m = proxy(address(new BuyCountShareMod()), "");
        buy(m, alice, 100, 0);
        buy(m, alice, 100, 0);   // 2 次
        buy(m, bob, 100, 0);     // 1 次
        tax(m, 0.3 ether);
        grad(m);
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok,) = m.call(abi.encodeWithSignature("claim()")); require(ok);
        assertEq(alice.balance - before, 0.2 ether, "alice 2/3");
    }

    function test_luckyDice() public {
        address m = proxy(address(new LuckyDiceMod()), abi.encode(uint256(5)));
        buy(m, alice, 100, 100005);   // wei 末位 5
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "dice refund");
    }

    function test_moonBag() public {
        address m = proxy(address(new MoonBagMod()), abi.encode(uint256(10000))); // 涨一倍
        buy(m, alice, 100, 0);
        buy(m, bob, 300, 0);
        tax(m, 0.4 ether);
        tk.setPrice(12500000000);   // 2 倍 → 触发
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok,) = m.call(abi.encodeWithSignature("claim()")); require(ok);
        assertEq(alice.balance - before, uint256(0.4 ether) * 101 / 401, "alice 101/401");
    }

    function test_panicButton() public {
        address m = proxy(address(new PanicButtonMod()), "");
        buy(m, alice, 100, 0);
        tax(m, 0.2 ether);
        uint256 before = alice.balance;
        vm.prank(bob);   // 任何人触发
        (bool ok,) = m.call(abi.encodeWithSignature("panic()")); require(ok);
        assertEq(alice.balance - before, 0.2 ether, "panic to last buyer");
    }

    function test_stakingTicket() public {
        address m = proxy(address(new StakingTicketMod()), abi.encode(uint256(1000e18)));
        buy(m, alice, 1000e18, 0);   // 达标
        buy(m, bob, 10e18, 0);       // 不达标
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "only ticket holder gets all");
    }

    function test_nightOwl() public {
        address m = proxy(address(new NightOwlMod()), "");
        vm.warp(3 * 3600);   // UTC 03:00（夜猫子时段）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "night owl refund");
    }
}
