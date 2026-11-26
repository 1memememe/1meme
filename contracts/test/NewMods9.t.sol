// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {HolderTierMod} from "../kit/mod_holderTier.sol";
import {LuckyTimestampMod} from "../kit/mod_luckyTimestamp.sol";
import {TopNetBuyerMod} from "../kit/mod_topNetBuyer.sol";
import {CharityMatchMod} from "../kit/mod_charityMatch.sol";
import {BlockJackpotMod} from "../kit/mod_blockJackpot.sol";
import {SixtySixMod} from "../kit/mod_sixtySix.sol";

contract NewMods9Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address charity = address(0xC0FFEE);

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

    function test_holderTier() public {
        address m = proxy(address(new HolderTierMod()), "");
        buy(m, alice, 100, 0);      // 100/200 = 50% ≥ 1%
        buy(m, bob, 100, 0);        // 50% ≥ 1%
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "alice half");
        assertEq(bob.balance - b0, 0.2 ether, "bob half");
    }

    function test_luckyTimestamp() public {
        address m = proxy(address(new LuckyTimestampMod()), abi.encode(uint256(7)));
        vm.warp(1234567);   // 末位 7
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "timestamp face");
    }

    function test_topNetBuyer() public {
        address m = proxy(address(new TopNetBuyerMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 500, 0);
        sell(m, bob, 400, 0);       // bob 净 100（与 alice 打平，后来的保持冠军）
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "tie keeps last champion");
    }

    function test_charityMatch() public {
        address m = proxy(address(new CharityMatchMod()), abi.encode(charity));
        buy(m, alice, 100, 0);
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 c0 = charity.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "buyer half");
        assertEq(charity.balance - c0, 0.2 ether, "charity half");
    }

    function test_blockJackpot() public {
        address m = proxy(address(new BlockJackpotMod()), abi.encode(uint256(10)));
        tax(m, 0.2 ether);
        vm.roll(block.number + 10);
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);      // 跨 10 块的第一笔
        assertEq(alice.balance - before, 0.2 ether, "block jackpot");
    }

    function test_sixtySix() public {
        address m = proxy(address(new SixtySixMod()), abi.encode(uint256(66)));
        tax(m, 0.2 ether);
        uint256 before = 0;
        for (uint256 i = 0; i < 65; i++) buy(m, alice, 1, 0);
        before = bob.balance;
        buy(m, bob, 1, 0);          // 第 66 笔
        assertEq(bob.balance - before, 0.2 ether, "66th buyer");
    }
}
