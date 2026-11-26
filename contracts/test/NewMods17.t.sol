// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {FeeTierMod} from "../kit/mod_feeTier.sol";
import {LastMinuteMod} from "../kit/mod_lastMinute.sol";
import {SnapshotAirdropMod} from "../kit/mod_snapshotAirdrop.sol";
import {DiceDuelMod} from "../kit/mod_diceDuel.sol";
import {BlockSpeedMod} from "../kit/mod_blockSpeed.sol";
import {MedalTierMod} from "../kit/mod_medalTier.sol";

contract MockPriceToken17 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
}

contract NewMods17Test is Test {
    MockPriceToken17 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        tk = new MockPriceToken17(6250000007);   // 末位 7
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

    function test_feeTier() public {
        address m = proxy(address(new FeeTierMod()), abi.encode(uint256(0.1 ether), uint256(1 ether)));
        buy(m, alice, 100, 1 ether);   // 全池档
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "full tier");
    }

    function test_lastMinute() public {
        address m = proxy(address(new LastMinuteMod()), abi.encode(uint256(60)));
        buy(m, alice, 100, 0);
        vm.warp(block.timestamp + 30);   // 窗口内
        buy(m, bob, 100, 0);
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "alice half");
        assertEq(bob.balance - b0, 0.2 ether, "bob half");
    }

    function test_snapshotAirdrop() public {
        address m = proxy(address(new SnapshotAirdropMod()), abi.encode(uint256(2)));
        buy(m, alice, 100, 0);
        buy(m, bob, 100, 0);   // 满 2 笔 → 快照 [alice,bob]
        tax(m, 0.4 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "snap alice");
        assertEq(bob.balance - b0, 0.2 ether, "snap bob");
    }

    function test_diceDuel() public {
        address m = proxy(address(new DiceDuelMod()), "");
        buy(m, alice, 100, 7);   // 末位 7 == 发行价末位 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "dice duel");
    }

    function test_blockSpeed() public {
        address m = proxy(address(new BlockSpeedMod()), abi.encode(uint256(3)));
        vm.roll(100);
        buy(m, alice, 100, 0);
        vm.roll(102);   // 间隔 2 ≤ 3
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "speed refund");
    }

    function test_medalTier() public {
        address m = proxy(address(new MedalTierMod()), abi.encode(uint256(0.1 ether), uint256(0.5 ether)));
        buy(m, alice, 100, 0.6 ether);   // 金牌
        buy(m, bob, 100, 0.2 ether);     // 银牌
        tax(m, 0.4 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.4 ether, "gold only");
    }
}
