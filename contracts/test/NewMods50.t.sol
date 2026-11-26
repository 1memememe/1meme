// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {MlmThreeMod} from "../kit/mod_mlmThree.sol";
import {MlmTierMod} from "../kit/mod_mlmTier.sol";
import {PairBonusMod} from "../kit/mod_pairBonus.sol";
import {PointBonusMod} from "../kit/mod_pointBonus.sol";
import {TalentBonusMod} from "../kit/mod_talentBonus.sol";
import {ReinvestLockMod} from "../kit/mod_reinvestLock.sol";

contract NewMods50Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);   // 推广员 A
    address bob = address(0xB0B);       // 下线 B
    address carol = address(0xCA201);   // 下线 C
    address dave = address(0xDA7E);     // 下线 D

    function setUp() public {
        vm.deal(token, 20 ether);
        vm.deal(address(this), 20 ether);
        vm.deal(alice, 1 ether);
        vm.deal(bob, 1 ether);
    }

    function proxy(address impl) internal returns (address) {
        address m = address(new ModProxy(impl, token, ""));
        vm.deal(m, 20 ether);
        return m;
    }
    function bind(address m, address who, address[] memory users) internal {
        vm.prank(who);
        (bool ok,) = m.call(abi.encodeWithSignature("bindBatch(address[])", users));
        require(ok, "bind");
    }
    function buy(address m, address who, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, 1000, paid));
        require(ok, "buy");
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v));
        require(ok, "tax");
    }

    function test_mlmThree() public {
        address m = proxy(address(new MlmThreeMod()));
        tax(m, 1 ether);
        address[] memory users = new address[](3);
        users[0] = bob; users[1] = carol; users[2] = dave;
        bind(m, alice, users);
        buy(m, bob, 0.01 ether);
        buy(m, carol, 0.01 ether);
        uint256 before = alice.balance;
        buy(m, dave, 0.01 ether);   // 第 3 人 → 出局
        assertEq(alice.balance - before, 0.02 ether, "3-3 payout");
    }

    function test_mlmTier() public {
        address m = proxy(address(new MlmTierMod()));
        tax(m, 1 ether);
        address[] memory u1 = new address[](1); u1[0] = bob;   bind(m, alice, u1);
        address[] memory u2 = new address[](1); u2[0] = carol; bind(m, bob, u2);
        address[] memory u3 = new address[](1); u3[0] = dave;  bind(m, carol, u3);
        uint256 a0 = alice.balance; uint256 b0 = bob.balance; uint256 c0 = carol.balance;
        buy(m, dave, 1 ether);
        assertEq(carol.balance - c0, 0.01 ether, "L1 1%");      // carol 是直推
        assertEq(bob.balance - b0, 0.005 ether, "L2 0.5%");     // bob 是间推
        assertEq(alice.balance - a0, 0.0025 ether, "L3 0.25%"); // alice 是三推
    }

    function test_pairBonus() public {
        address m = proxy(address(new PairBonusMod()));
        tax(m, 1 ether);
        address[] memory users = new address[](2);
        users[0] = bob; users[1] = carol;
        bind(m, alice, users);
        buy(m, bob, 0.01 ether);    // 左腿 1
        uint256 before = alice.balance;
        buy(m, carol, 0.01 ether);  // 右腿 1 → 对碰
        assertEq(alice.balance - before, 0.01 ether, "pair bonus");
    }

    function test_pointBonus() public {
        address m = proxy(address(new PointBonusMod()));
        tax(m, 1 ether);
        address[] memory users = new address[](1); users[0] = bob;
        bind(m, alice, users);
        uint256 before = alice.balance;
        buy(m, bob, 0.01 ether);
        assertEq(alice.balance - before, 0.0005 ether, "point bonus");
    }

    function test_talentBonus() public {
        address m = proxy(address(new TalentBonusMod()));
        tax(m, 1 ether);
        address[] memory users = new address[](1); users[0] = bob;
        bind(m, alice, users);
        buy(m, bob, 0.02 ether);   // 不够 0.05，不发
        assertEq(alice.balance, 1 ether, "no talent yet");
        uint256 before = alice.balance;
        buy(m, bob, 0.05 ether);   // 达标
        assertEq(alice.balance - before, 0.02 ether, "talent bonus");
        uint256 afterFirst = alice.balance;
        buy(m, bob, 0.05 ether);   // 每个下线只发一次
        assertEq(alice.balance, afterFirst, "only once");
    }

    function test_reinvestLock() public {
        address m = proxy(address(new ReinvestLockMod()));
        tax(m, 1 ether);
        address[] memory users = new address[](1); users[0] = bob;
        bind(m, alice, users);
        buy(m, bob, 1 ether);      // alice 冻结 2% = 0.02
        assertEq(alice.balance, 1 ether, "still locked");
        uint256 before = alice.balance;
        buy(m, alice, 0.01 ether); // 自己复投 → 解锁
        assertEq(alice.balance - before, 0.02 ether, "unlocked");
    }
}
