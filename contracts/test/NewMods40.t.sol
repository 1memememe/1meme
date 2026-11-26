// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {MinBuyMod} from "../kit/mod_minBuy.sol";
import {MaxBuyMod} from "../kit/mod_maxBuy.sol";
import {PriceRoundMod} from "../kit/mod_priceRound.sol";
import {BuyRoundMod} from "../kit/mod_buyRound.sol";
import {OddEvenHourMod} from "../kit/mod_oddEvenHour.sol";
import {ZeroOneMod} from "../kit/mod_zeroOne.sol";

contract MockPriceToken40 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods40Test is Test {
    MockPriceToken40 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken40(1000);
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

    function test_minBuy() public {
        address m = proxy(address(new MinBuyMod()), "");
        buy(m, alice, 1, 0.5 ether);
        buy(m, bob, 1, 0.1 ether);   // 最小单笔
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "min buy");
    }

    function test_maxBuy() public {
        address m = proxy(address(new MaxBuyMod()), "");
        buy(m, alice, 1, 0.1 ether);
        buy(m, bob, 1, 0.9 ether);   // 最大单笔
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "max buy");
    }

    function test_priceRound() public {
        address m = proxy(address(new PriceRoundMod()), "");
        tk.setPrice(2000);   // 1000 的倍数
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price round");
    }

    function test_buyRound() public {
        address m = proxy(address(new BuyRoundMod()), "");
        buy(m, alice, 100, 10000);   // 10000 倍数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "buy round");
    }

    function test_oddEvenHour() public {
        address m = proxy(address(new OddEvenHourMod()), "");
        vm.warp(2 * 3600);   // 2 点偶数
        buy(m, alice, 1, 0);
        vm.warp(3 * 3600);   // 3 点奇数
        buy(m, bob, 1, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "hour pair");
    }

    function test_zeroOne() public {
        address m = proxy(address(new ZeroOneMod()), "");
        buy(m, alice, 100, 101);   // 末位 1
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "zero one");
    }
}
