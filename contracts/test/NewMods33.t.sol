// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckySquareMod} from "../kit/mod_luckySquare.sol";
import {BlockEvenMod} from "../kit/mod_blockEven.sol";
import {Payday15Mod} from "../kit/mod_payday15.sol";
import {QuietHourMod} from "../kit/mod_quietHour.sol";
import {GoldenMinuteMod} from "../kit/mod_goldenMinute.sol";
import {NiceNumberMod} from "../kit/mod_niceNumber.sol";

contract NewMods33Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);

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

    function test_luckySquare() public {
        address m = proxy(address(new LuckySquareMod()), "");
        vm.roll(144);   // 12^2
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "square block");
    }

    function test_blockEven() public {
        address m = proxy(address(new BlockEvenMod()), "");
        vm.roll(100);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "even block");
    }

    function test_payday15() public {
        address m = proxy(address(new Payday15Mod()), "");
        vm.warp(14 * 86400);   // 1970-01-15
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "mid month");
    }

    function test_quietHour() public {
        address m = proxy(address(new QuietHourMod()), abi.encode(uint256(10)));
        vm.warp(20 * 60);   // 距 init 20 分钟 ≥ 10
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "quiet hour");
    }

    function test_goldenMinute() public {
        address m = proxy(address(new GoldenMinuteMod()), "");
        vm.warp(12 * 3600 + 34 * 60);   // 12:34
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "golden minute");
    }

    function test_niceNumber() public {
        address m = proxy(address(new NiceNumberMod()), "");
        buy(m, alice, 100, 123456);   // 末三位 456 顺子
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "nice number");
    }
}
