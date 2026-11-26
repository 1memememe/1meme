// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {AirdropToolMod} from "../kit/mod_airdropTool.sol";
import {MysteryBoxMod} from "../kit/mod_mysteryBox.sol";
import {DecayDividendMod} from "../kit/mod_decayDividend.sol";

/// 铁律不变量：外部捐赠永远不属于奖励——任何 pot 上限模块都发不出捐赠部分
contract NewMods58Test is Test {
    address token = address(0x700E1);
    address a = address(0xA11CE);

    function test_airdrop_donation_stays() public {
        address payable m = payable(address(new ModProxy(address(new AirdropToolMod()), token, abi.encode(uint256(100)))));
        vm.deal(token, 2 ether);
        vm.prank(token); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        vm.deal(address(this), 3 ether); (bool o2,) = m.call{value: 3 ether}(""); require(o2);   // 捐赠 3
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 0, 0)); require(o3);
        vm.prank(token); (bool o4,) = m.call{gas: 5_000_000}(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o4);
        assertEq(m.balance, 3 ether, "pot drained, donation untouched");
    }

    function test_mysteryBox_donation_stays() public {
        address payable m = payable(address(new ModProxy(address(new MysteryBoxMod()), token, "")));
        vm.deal(token, 1 ether);
        vm.prank(token); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        vm.deal(address(this), 2 ether); (bool o2,) = m.call{value: 2 ether}(""); require(o2);
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 0, 0)); require(o3);
        vm.prank(token); (bool o4,) = m.call{gas: 5_000_000}(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o4);
        assertEq(m.balance, 2 ether, "mystery box pot drained, donation untouched");
    }

    function test_decayDividend_donation_stays() public {
        address payable m = payable(address(new ModProxy(address(new DecayDividendMod()), token, "")));
        vm.deal(token, 1 ether);
        vm.prank(token); (bool o1,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o1);
        vm.deal(address(this), 4 ether); (bool o2,) = m.call{value: 4 ether}(""); require(o2);
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", a, 100, 0)); require(o3);
        vm.prank(token); (bool o4,) = m.call{gas: 5_000_000}(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o4);
        vm.prank(a); (bool o5,) = m.call(abi.encodeWithSignature("claim()")); require(o5);
        assertEq(m.balance, 4 ether, "claim drains pot only, donation untouched");
    }
}
