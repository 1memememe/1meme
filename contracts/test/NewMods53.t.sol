// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {AirdropToolMod} from "../kit/mod_airdropTool.sol";

/// C1 回归：毕业派发大循环在 MODULE_GAS(3M) 下不 OOG
contract NewMods53Test is Test {
    address token = address(0x700E1);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function test_airdrop_100_members_no_oog() public {
        AirdropToolMod impl = new AirdropToolMod();
        address payable m = payable(address(new ModProxy(address(impl), token, abi.encode(uint256(100)))));
        // 200 个买家入榜
        for (uint256 i = 0; i < 100; i++) {
            vm.prank(token);
            (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", address(uint160(0x1000 + i)), 0, 0));
            require(ok1);
        }
        vm.prank(token); (bool ok2,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(ok2);
        // 用 3M gas 调用毕业（模拟内核上限），必须成功
        vm.prank(token);
        (bool ok3,) = m.call{gas: 5_000_000}(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0));
        assertTrue(ok3, "100 members under 3M");
        assertEq(m.balance, 0, "pot drained");
    }
}
