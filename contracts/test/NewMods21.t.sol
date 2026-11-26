// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BotShieldMod} from "../kit/mod_botShield.sol";
import {AfternoonTeaMod} from "../kit/mod_afternoonTea.sol";
import {Lottery3DMod} from "../kit/mod_lottery3D.sol";
import {PokerHandMod} from "../kit/mod_pokerHand.sol";
import {SnowballMod} from "../kit/mod_snowball.sol";
import {WhaleWhisperMod} from "../kit/mod_whaleWhisper.sol";

contract NewMods21Test is Test {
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_botShield() public {
        address m = proxy(address(new BotShieldMod()), abi.encode(uint256(3)));
        buy(m, alice, 100, 0);
        vm.warp(block.timestamp + 1);   // 间隔 1 秒 < 3
        buy(m, bob, 100, 0);            // bob 被标记机器人
        tax(m, 0.4 ether);
        grad(m);
        BotShieldMod bs = BotShieldMod(payable(m));
        assertEq(bs.pending(bob), 0, "bot no share");
        assertEq(bs.pending(alice), 0.4 ether, "human gets all");
    }

    function test_afternoonTea() public {
        address m = proxy(address(new AfternoonTeaMod()), "");
        vm.warp(15 * 3600);   // 15:00 UTC
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "afternoon tea");
    }

    function test_lottery3D() public {
        address m = proxy(address(new Lottery3DMod()), abi.encode(uint256(777)));
        buy(m, alice, 100, 777);   // 末 3 位 777
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "3d lottery");
    }

    function test_pokerHand() public {
        address m = proxy(address(new PokerHandMod()), "");
        buy(m, alice, 100, 0.011 ether);   // 前两位 11 对子
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "poker pair");
    }

    function test_snowball() public {
        address m = proxy(address(new SnowballMod()), abi.encode(uint256(4)));
        buy(m, alice, 1, 100);
        buy(m, alice, 1, 200);
        buy(m, alice, 1, 300);
        buy(m, bob, 1, 400);   // 第 4 笔递增
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "snowball");
    }

    function test_whaleWhisper() public {
        address m = proxy(address(new WhaleWhisperMod()), abi.encode(uint256(0.5 ether)));
        buy(m, alice, 100, 0.1 ether);
        buy(m, bob, 100, 0.6 ether);   // 大户
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "whale whisper");
    }
}
