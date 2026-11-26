// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {AssembledToken} from "../kit/assembled_all.sol";
import {CharityMod} from "../kit/mod_charity.sol";
import {ModProxy} from "../kit/ModProxy.sol";

/// 慈善模块：直接单测（不依赖 AssembledToken 的模块列表）
contract CharityModTest is Test {
    address alice = address(0xA11CE);

    function mod(address tk, bytes memory data) internal returns (CharityMod) {
        return CharityMod(payable(address(new ModProxy(address(new CharityMod()), tk, data))));
    }

    address charity = address(0xC0FFEE);
    address token = address(0x700E1);

    function test_donate() public {
        CharityMod m = mod(token, abi.encode(charity));
        vm.deal(address(m), 1 ether);
        uint256 before = charity.balance;
        vm.prank(token);                       // 内核才调 onTax
        m.onTax(0.5 ether);
        assertEq(charity.balance - before, 0.5 ether, "donate");
    }

    function test_hooksOnlyToken() public {
        CharityMod m = mod(token, abi.encode(charity));
        vm.prank(address(0xB0B));
        vm.expectRevert(bytes("only token"));
        m.onTax(1);
    }

        function test_zeroCharityReverts() public {
        address impl = address(new CharityMod());
        vm.expectRevert(bytes("charity"));
        new ModProxy(impl, token, abi.encode(address(0)));
    }

    function test_refusingCharityFallsBackToCreator() public {
        // 用一个没有 receive 的合约当慈善地址
        Rejector r = new Rejector();
        CharityMod m = mod(token, abi.encode(address(r)));
        vm.deal(address(m), 1 ether);
        // token 必须能响应 creator()；用假 token 合约
        FakeToken ft = new FakeToken(alice);
        CharityMod m2 = mod(address(ft), abi.encode(address(r)));
        vm.deal(address(m2), 1 ether);
        uint256 before = alice.balance;
        vm.prank(address(ft));
        m2.onTax(0.4 ether);
        assertEq(alice.balance - before, 0.4 ether, "fallback to creator");
    }
}

contract Rejector { }

contract FakeToken {
    address public creator;
    constructor(address c) { creator = c; }
    receive() external payable {}
}
