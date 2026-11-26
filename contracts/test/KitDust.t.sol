// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {AssembledToken} from "../kit/assembled_all.sol";
import {console} from "forge-std/console.sol";

/// 验证：税分配不留灰尘在代币合约里
contract KitDustTest is Test, KitHelper {
    AssembledToken token;
    address alice = address(0xA11CE);

    function setUp() public {
        vm.deal(alice, 100 ether);
        // 4 个模块 + 33.33% 税给模块（故意除不尽）
        token = new AssembledToken("D", "D", "{}", address(this), address(0xBEEF),
            address(0x10ED43C718714eb63d5aA57B78B54704E256024E),
            P(300, 500, 15 ether, 3333, 0, 0, 0, 0, 0, 0, 0, 0, 0));
    }

    function test_noDustLeft() public {
        uint256 value = 0.1 ether;
        uint256 tax = value * 300 / 10000;      // 3%
        uint256 fee = value * 100 / 10000;      // 1%
        uint256 net = value - tax - fee;        // 曲线储备，本来就该留在合约里

        uint256 balBefore = address(token).balance;
        vm.prank(alice);
        token.buy{value: value}(0);
        uint256 balAfter = address(token).balance;

        console.log("net (should stay)", net);
        console.log("balance delta", balAfter - balBefore);
        // 差额只能是曲线储备，不能有任何"税分配剩下的灰尘"
        assertEq(balAfter - balBefore, net, "dust stuck in token");
    }
}
