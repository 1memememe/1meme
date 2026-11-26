// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {OddTailMod} from "../kit/mod_oddTail.sol";
import {Block3Mod} from "../kit/mod_block3.sol";
import {FiboBlockMod} from "../kit/mod_fiboBlock.sol";
import {AmountRange2Mod} from "../kit/mod_amountRange2.sol";
import {ThreeZerosMod} from "../kit/mod_threeZeros.sol";
import {LuckStarMod} from "../kit/mod_luckStar.sol";

contract MockPriceToken26 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
}

contract NewMods26Test is Test {
    MockPriceToken26 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken26(100);   // 发行价 100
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

    function test_oddTail() public {
        address m = proxy(address(new OddTailMod()), "");
        buy(m, alice, 100, 101);   // 末位奇数
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "odd tail");
    }

    function test_block3() public {
        address m = proxy(address(new Block3Mod()), "");
        vm.roll(100);
        buy(m, alice, 1, 0);
        vm.roll(101);
        buy(m, alice, 1, 0);
        vm.roll(102);
        buy(m, alice, 1, 0);   // 三连块
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "three blocks");
    }

    function test_fiboBlock() public {
        address m = proxy(address(new FiboBlockMod()), "");
        vm.roll(155);   // 后两位 55 是斐波那契
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "fibo block");
    }

    function test_amountRange2() public {
        address m = proxy(address(new AmountRange2Mod()), "");
        buy(m, alice, 100, 0.02 ether);   // 在 [0.01, 0.05]
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "range A");
    }

    function test_threeZeros() public {
        address m = proxy(address(new ThreeZerosMod()), "");
        buy(m, alice, 100, 3000);   // 末三位 000
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple zero");
    }

    function test_luckStar() public {
        address m = proxy(address(new LuckStarMod()), "");
        buy(m, alice, 100, 107);   // |107-100| = 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky star");
    }
}
