// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {LaunchpadV19} from "../kit/LaunchpadV19.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {AssembledToken} from "../kit/assembled_all.sol";

contract V19bTest is Test, KitHelper {
    LaunchpadV19 factory;
    address platform = address(0xBEEF);
    address alice = address(0xA11CE);

    function setUp() public {
        factory = new LaunchpadV19(platform);
        vm.deal(alice, 10 ether);
    }

    function _parts() internal view returns (bytes memory code, bytes memory args) {
        KernelBase.P memory p = P(300, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        code = type(AssembledToken).creationCode;
        args = abi.encode("N", "N", "{}", alice, platform, address(0x10ED43C718714eb63d5aA57B78B54704E256024E), p);
    }

    /// 同一份代码 + 不同参数 → 都能通过白名单
    function test_whitelistByCodeNotArgs() public {
        (bytes memory code, bytes memory args) = _parts();
        vm.prank(platform);
        factory.approveCode(keccak256(code), true);

        vm.prank(alice);
        address t1 = factory.deploy{value: 0.001 ether}(code, args, keccak256("s1"));

        KernelBase.P memory p2 = P(500, 500, 30 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        bytes memory args2 = abi.encode("M", "M", "{}", alice, platform, address(0x10ED43C718714eb63d5aA57B78B54704E256024E), p2);
        vm.prank(alice);
        address t2 = factory.deploy{value: 0.001 ether}(code, args2, keccak256("s2"));

        assertTrue(t1 != t2, "different tokens");
        assertEq(factory.tokenCount(), 2);
        assertEq(KernelBase(payable(t1)).buyTaxBps(), 300);
        assertEq(KernelBase(payable(t2)).buyTaxBps(), 500);
    }

    /// 未登记代码仍被拒绝
    function test_rejectUnknownCode() public {
        (bytes memory code, bytes memory args) = _parts();
        vm.prank(alice);
        vm.expectRevert(bytes("code not approved"));
        factory.deploy{value: 0.001 ether}(code, args, 0);
    }
}
