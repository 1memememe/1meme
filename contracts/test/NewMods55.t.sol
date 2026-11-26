// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {WeekChallengeMod} from "../kit/mod_weekChallenge.sol";

/// 周期重置回归：上周冠军本周不继承累计量
contract NewMods55Test is Test {
    address token = address(0x700E1);
    address a = address(0xA11CE);
    address b = address(0xB0B);

    function test_week_reset() public {
        address payable m = payable(address(new ModProxy(address(new WeekChallengeMod()), token, "")));
        vm.deal(token, 1 ether);
        vm.deal(m, 1 ether);
        vm.prank(token); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        // 第 1 周：a 买 3，冠军=a，拿池
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 0, 3 ether)); require(o2);
        vm.warp(8 days);
        // 触发 _roll：a 拿奖，周期重置
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", b, 0, 1 ether)); require(o3);
        // 第 2 周：b 买 2 超过 a（a 应已清零），冠军=b
        vm.prank(token); (bool o4,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", b, 0, 1 ether)); require(o4);
        WeekChallengeMod mm = WeekChallengeMod(m);
        assertEq(mm.champion(), b, "champion reset to b");
    }
}
