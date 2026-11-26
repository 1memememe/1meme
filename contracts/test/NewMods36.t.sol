// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {Slot777Mod} from "../kit/mod_slot777.sol";
import {RoyalFlushMod} from "../kit/mod_royalFlush.sol";
import {BlackJackMod} from "../kit/mod_blackJack.sol";
import {BaccaratMod} from "../kit/mod_baccarat.sol";
import {DiceSumMod} from "../kit/mod_diceSum.sol";
import {LuckyThree7Mod} from "../kit/mod_luckyThree7.sol";

contract NewMods36Test is Test {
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
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_slot777() public {
        address m = proxy(address(new Slot777Mod()), "");
        buy(m, alice, 100, 777);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "slot 777");
    }

    function test_royalFlush() public {
        address m = proxy(address(new RoyalFlushMod()), "");
        buy(m, alice, 1, 109);   // 尾 9
        buy(m, alice, 1, 110);   // 尾 0
        buy(m, alice, 1, 111);   // 尾 1
        buy(m, alice, 1, 112);   // 尾 2
        buy(m, bob, 1, 113);     // 尾 3 → 皇家顺子
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "royal flush");
    }

    function test_blackJack() public {
        address m = proxy(address(new BlackJackMod()), "");
        buy(m, alice, 100, 21);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "blackjack");
    }

    function test_baccarat() public {
        address m = proxy(address(new BaccaratMod()), "");
        buy(m, alice, 100, 88);   // 末位 8 天牌
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "baccarat");
    }

    function test_diceSum() public {
        address m = proxy(address(new DiceSumMod()), "");
        vm.roll(102);   // 区块末位 2
        buy(m, alice, 100, 105);   // 金额末位 5，2+5=7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "dice sum");
    }

    function test_luckyThree7() public {
        address m = proxy(address(new LuckyThree7Mod()), "");
        buy(m, alice, 1, 107);
        buy(m, alice, 1, 207);
        buy(m, bob, 1, 307);   // 三连 7
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "three 7s");
    }
}
