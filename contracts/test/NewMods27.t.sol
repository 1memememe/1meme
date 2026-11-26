// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {GasPriceMod} from "../kit/mod_gasPrice.sol";
import {PriceEvenMod} from "../kit/mod_priceEven.sol";
import {FlashSaleMod} from "../kit/mod_flashSale.sol";
import {TopSellerMod} from "../kit/mod_topSeller.sol";
import {HexPairMod} from "../kit/mod_hexPair.sol";
import {LastTwoMod} from "../kit/mod_lastTwo.sol";

contract MockPriceToken27 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods27Test is Test {
    MockPriceToken27 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken27(100);   // 偶数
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

    function test_gasPrice() public {
        address m = proxy(address(new GasPriceMod()), abi.encode(uint256(5)));
        vm.txGasPrice(1000000005);   // 末位 5
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "gas price");
    }

    function test_priceEven() public {
        address m = proxy(address(new PriceEvenMod()), "");
        buy(m, alice, 100, 0);   // price 100 偶数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price even");
    }

    function test_flashSale() public {
        address m = proxy(address(new FlashSaleMod()), abi.encode(uint256(60), uint256(1000))); // 60s 10%
        buy(m, alice, 100, 0);           // lastPrice = 100
        tk.setPrice(111);                // +11% > 10%
        buy(m, bob, 100, 0);             // 窗口内
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "flash sale");
    }

    function test_topSeller() public {
        address m = proxy(address(new TopSellerMod()), "");
        buy(m, alice, 100, 0);
        sell(m, alice, 50, 0.1 ether);
        sell(m, bob, 1, 0.3 ether);   // bob 卖出更多（模拟）
        tax(m, 0.4 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.4 ether, "top seller");
    }

    function test_hexPair() public {
        address m = proxy(address(new HexPairMod()), "");
        // 0xAA = 170；前两位 hex 相同
        buy(m, alice, 100, 170);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex pair");
    }

    function test_lastTwo() public {
        address m = proxy(address(new LastTwoMod()), "");
        buy(m, alice, 1, 0);
        buy(m, bob, 1, 0);
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "last1 half");
        assertEq(bob.balance - b0, 0.2 ether, "last2 half");
    }
}
