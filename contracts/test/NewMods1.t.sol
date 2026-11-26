// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {FirstBuyBackMod} from "../kit/mod_firstBuyBack.sol";
import {GraduationEggMod} from "../kit/mod_graduationEgg.sol";
import {LuckyNumberMod} from "../kit/mod_luckyNumber.sol";
import {BurnPartyMod} from "../kit/mod_burnParty.sol";
import {TimeVaultMod} from "../kit/mod_timeVault.sol";
import {TaxRebateMod} from "../kit/mod_taxRebate.sol";

contract NewMods1Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address DEAD = address(0xdEaD);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }

    function test_firstBuyBackPaysOnGraduation() public {
        address m = proxy(address(new FirstBuyBackMod()), "");
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.5 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.5 ether))); require(ok2);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok3);
        assertEq(alice.balance - before, 0.5 ether, "first buyer paid");
    }

    function test_graduationEggWinsRealBuyer() public {
        address m = proxy(address(new GraduationEggMod()), "");
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.3 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.3 ether))); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok3);
        GraduationEggMod g = GraduationEggMod(payable(m));
        assertEq(g.winner(), alice, "winner is buyer");
        assertEq(g.prize(), 0.3 ether, "prize");
    }

    function test_luckyNumberRefunds() public {
        address m = proxy(address(new LuckyNumberMod()), abi.encode(uint256(1000)));
        // tokensOut=1000 能被 1000 整除 → 中奖
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 1000, 0)); require(ok1);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "refunded");
    }

    function test_burnPartyBurns() public {
        address m = proxy(address(new BurnPartyMod()), abi.encode(uint256(2)));
        vm.prank(token);
        (bool ok1,) = m.call{value: 0.1 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.1 ether))); require(ok1);
        uint256 before = DEAD.balance;
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok2); // counter=1
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok3); // counter=2 → burn
        assertEq(DEAD.balance - before, 0.1 ether, "burned");
    }

    function test_timeVaultUnlock() public {
        address m = proxy(address(new TimeVaultMod()), abi.encode(uint256(1))); // 1 天
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok2);
        vm.warp(block.timestamp + 1 days + 1);
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok3,) = m.call(abi.encodeWithSignature("claim()")); require(ok3);
        assertEq(alice.balance - before, 0.4 ether, "vault claimed");
    }

    function test_taxRebateAfterPeriod() public {
        address m = proxy(address(new TaxRebateMod()), abi.encode(uint256(30)));
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0.1 ether)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        vm.warp(block.timestamp + 31 days);
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok3); // 触发结算
        uint256 before = alice.balance;
        vm.prank(alice);
        (bool ok4,) = m.call(abi.encodeWithSignature("claim()")); require(ok4);
        assertEq(alice.balance - before, 0.2 ether, "rebate");
    }
}
