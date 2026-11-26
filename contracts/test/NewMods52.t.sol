// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {TaxRebateMod} from "../kit/mod_taxRebate.sol";

/// 安全修复回归：taxRebate 第一个领取者不得清零 pot/totalVolume
contract NewMods52Test is Test {
    address token = address(0x700E1);
    address a1 = address(0xA11CE);
    address a2 = address(0xA22CE);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function test_taxRebate_multiClaimer() public {
        address m = address(new ModProxy(address(new TaxRebateMod()), token, abi.encode(uint256(30))));
        vm.deal(m, 1 ether);
        vm.prank(token); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        // 结算
        vm.warp(31 days);
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o2);
        // a1 占 3/4 量，a2 占 1/4
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a1, 0, 300 ether)); require(o3);
        vm.prank(token); (bool o4,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a2, 0, 100 ether)); require(o4);
        uint256 b1 = a1.balance;
        vm.prank(a1); (bool o5,) = m.call(abi.encodeWithSignature("claim()")); require(o5);
        assertEq(a1.balance - b1, 0.75 ether, "a1 3/4");
        uint256 b2 = a2.balance;
        vm.prank(a2); (bool o6,) = m.call(abi.encodeWithSignature("claim()")); require(o6);
        assertEq(a2.balance - b2, 0.25 ether, "a2 1/4 intact");
    }
}
