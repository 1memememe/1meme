// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {DividendMod} from "../kit/mod_dividend.sol";

contract ModProxyTest is Test {
    address impl;
    address token = address(0x700E1);
    address alice = address(0xA11CE);

    function setUp() public {
        vm.deal(token, 10 ether);
        impl = address(new DividendMod());
    }

    function test_proxyIsolationAndHooks() public {
        ModProxy p1 = new ModProxy(impl, token, "");
        ModProxy p2 = new ModProxy(impl, address(0xB0B), "");
        // 各自绑定自己的 token
        assertEq(DividendMod(payable(address(p1))).token(), token, "p1 token");
        assertEq(DividendMod(payable(address(p2))).token(), address(0xB0B), "p2 token");
        // 状态隔离：p1 记账不影响 p2
        vm.prank(token);
        (bool ok1,) = address(p1).call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0));
        require(ok1, "p1 buy");
        assertEq(DividendMod(payable(address(p1))).totalWeight(), 100, "p1 weight");
        assertEq(DividendMod(payable(address(p2))).totalWeight(), 0, "p2 isolated");
        // 越权被拒
        vm.prank(alice);
        vm.expectRevert(bytes("only token"));
        (bool ok2,) = address(p1).call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 1, 0));
        ok2;   // expectRevert 已断言 revert 且带 only token 数据
    }

    function test_doubleInitReverts() public {
        ModProxy p = new ModProxy(impl, token, "");
        vm.prank(address(0xBAD));
        vm.expectRevert(bytes("init"));
        DividendMod(payable(address(p))).init(token, "");
    }
}
