// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckyBuyerMod} from "../kit/mod_luckyBuyer.sol";
import {HashLuckMod} from "../kit/mod_hashLuck.sol";
import {BornWinnerMod} from "../kit/mod_bornWinner.sol";
import {FourLeafMod} from "../kit/mod_fourLeaf.sol";
import {LuckyPairMod} from "../kit/mod_luckyPair.sol";
import {FullHouseMod} from "../kit/mod_fullHouse.sol";

contract NewMods14Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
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

    function test_luckyBuyer() public {
        address m = proxy(address(new LuckyBuyerMod()), abi.encode(uint256(2)));
        buy(m, alice, 100, 0);   // 第 1 位
        buy(m, bob, 100, 0);     // 第 2 位
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "2nd registered buyer");
    }

    function test_hashLuck() public {
        address m = proxy(address(new HashLuckMod()), abi.encode(uint256(7)));
        // 找使 hash 末位=7 的块号：直接扫描
        vm.roll(1);
        address who = alice;
        bool hit = false;
        for (uint256 b = 1; b < 40; b++) {
            vm.roll(b);
            uint256 h = uint256(keccak256(abi.encodePacked(who, block.number)));
            if (h % 10 == 7) { buy(m, who, 100, 0); hit = true; break; }
        }
        require(hit, "no hit block");
        uint256 before = who.balance;
        tax(m, 0.2 ether);
        assertEq(who.balance - before, 0.06 ether, "hash luck");
    }

    function test_bornWinner() public {
        address m = proxy(address(new BornWinnerMod()), abi.encode(uint256(0)));
        // 找末位 0 的地址：用作弊码生成
        address zeroEnd = address(0xA10E);   // 十进制末位 0（41230）
        vm.deal(zeroEnd, 1 ether);
        buy(m, zeroEnd, 100, 0);
        uint256 before = zeroEnd.balance;
        tax(m, 0.2 ether);
        assertEq(zeroEnd.balance - before, 0.2 ether, "born winner");
    }

    function test_fourLeaf() public {
        address m = proxy(address(new FourLeafMod()), "");
        tax(m, 0.2 ether);
        buy(m, alice, 1, 0);
        buy(m, alice, 1, 0);
        buy(m, alice, 1, 0);
        uint256 before = bob.balance;
        buy(m, bob, 1, 0);   // 第 4 笔
        assertEq(bob.balance - before, 0.2 ether, "four leaf");
    }

    function test_luckyPair() public {
        address m = proxy(address(new LuckyPairMod()), "");
        buy(m, alice, 100, 0.011 ether);   // 前两位 11
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "lucky pair");
    }

    function test_fullHouse() public {
        address m = proxy(address(new FullHouseMod()), "");
        buy(m, alice, 1, 0); buy(m, alice, 1, 0); buy(m, alice, 1, 0);   // 3 买
        sell(m, alice, 1, 0); sell(m, alice, 1, 0);                      // 2 卖
        tax(m, 0.3 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.3 ether, "full house");
    }
}
