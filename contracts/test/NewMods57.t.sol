// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {CharityMod} from "../kit/mod_charity.sol";
import {CreatorFeeMod} from "../kit/mod_creatorFee.sol";

/// 铁律回归：奖励只发税收累积（stuck），外部捐赠不得被发出去
contract NewMods57Test is Test {
    address token = address(0x700E1);
    address charityAddr = address(0xC4A1);
    address creatorAddr = address(0xC2EA);

    function test_charity_donation_not_sent() public {
        CharityMod impl = new CharityMod();
        address payable m = payable(address(new ModProxy(address(impl), token, abi.encode(charityAddr))));
        vm.deal(m, 1 ether);   // 外部误转捐赠
        CharityMod(m).retry();
        assertEq(m.balance, 1 ether, "donation stays, not rewarded");
        // 正常税收通道不受影响：token 直付 onTax → 立即捐出
        vm.deal(token, 1 ether);
        vm.prank(token);
        (bool ok1,) = m.call{value: 0.5 ether}(abi.encodeWithSignature("onTax(uint256)", 0.5 ether));
        require(ok1);
        assertEq(m.balance, 1 ether, "tax forwarded, donation untouched");
        assertEq(charityAddr.balance, 0.5 ether, "charity got the tax");
    }

    function test_creatorFee_donation_not_withdrawable() public {
        CreatorFeeMod impl = new CreatorFeeMod();
        address payable m = payable(address(new ModProxy(address(impl), token, abi.encode(creatorAddr))));
        vm.deal(m, 1 ether);   // 外部误转捐赠
        vm.expectRevert("empty");   // stuck=0，捐赠不可提取
        vm.prank(creatorAddr);
        CreatorFeeMod(m).withdraw();
        assertEq(m.balance, 1 ether, "donation stays");
    }
}
