// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {YoloMod} from "../kit/mod_yolo.sol";
import {RoundTripperMod} from "../kit/mod_roundTripper.sol";
import {OddBlockMod} from "../kit/mod_oddBlock.sol";
import {OddEvenPairMod} from "../kit/mod_oddEvenPair.sol";
import {FullMoonMod} from "../kit/mod_fullMoon.sol";
import {MagicNumberMod} from "../kit/mod_magicNumber.sol";

contract MockToken12 {
    uint256 public realQuote_;
    constructor() {}
    function realQuote() external view returns (uint256) { return realQuote_; }
    function setQuote(uint256 q) external { realQuote_ = q; }
}

contract NewMods12Test is Test {
    MockToken12 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockToken12();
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

    function test_yolo() public {
        address m = proxy(address(new YoloMod()), abi.encode(uint256(500))); // 5%
        tk.setQuote(1 ether);       // 已有 1 BNB 募资
        buy(m, bob, 100, 0.1 ether); // 10% ≥ 5%
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "yolo refund");
    }

    function test_roundTripper() public {
        address m = proxy(address(new RoundTripperMod()), "");
        buy(m, alice, 100, 0.1 ether);
        sell(m, alice, 100, 0.3 ether);   // 净赚 0.2
        buy(m, bob, 100, 0.5 ether);
        tax(m, 0.3 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.3 ether, "round tripper wins");
    }

    function test_oddBlock() public {
        address m = proxy(address(new OddBlockMod()), "");
        vm.roll(101);   // 奇数块
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "odd block refund");
    }

    function test_oddEvenPair() public {
        address m = proxy(address(new OddEvenPairMod()), "");
        vm.roll(101);   // 奇数块
        buy(m, alice, 100, 0);
        vm.roll(102);   // 偶数块
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "pair refund");
    }

    function test_fullMoon() public {
        address m = proxy(address(new FullMoonMod()), "");
        // 满月基准 2023-01-06；+1 个周期回到满月窗口内
        vm.warp(1672963200 + 1);   // 基准 + 1 秒
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "full moon refund");
    }

    function test_magicNumber() public {
        address m = proxy(address(new MagicNumberMod()), abi.encode(uint256(0.088 ether)));
        buy(m, alice, 100, 0.088 ether);   // 精确魔数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "magic number refund");
    }
}
