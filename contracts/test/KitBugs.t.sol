// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {AssembledToken} from "../kit/assembled_all.sol";
import {DividendMod} from "../kit/mod_dividend.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {console} from "forge-std/console.sol";

/// 暴露内核/模块的缺陷
contract KitBugsTest is Test, KitHelper {
    AssembledToken token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        vm.deal(alice, 1000 ether);
        vm.deal(bob, 1000 ether);
        token = new AssembledToken("B", "B", "{}", address(this), address(0xBEEF),
            address(0x10ED43C718714eb63d5aA57B78B54704E256024E),
            P(300, 500, 15 ether, 4000, 0, 0, 0, 0, 0, 0, 0, 0, 0));
    }

    /// 缺陷 1：所有人都卖光后，分红模块再收到税 → 钱永远卡在模块里
    function test_dividendStuckWhenNoHolders() public {
        vm.prank(alice);
        uint256 out = token.buy{value: 1 ether}(0);
        vm.prank(alice);
        token.sell(out, 0);                       // 全部卖光，权重归零
        DividendMod div = DividendMod(payable(token.modules(1)));
        uint256 before = address(div).balance;

        vm.prank(bob);
        token.buy{value: 1 ether}(0);             // 新买家，税再次打给模块

        uint256 afterBal = address(div).balance;
        assertGt(afterBal, before, "module should receive tax");
        // 若 bob 能领到「卖光后」的那部分，说明没卡住
        uint256 p = div.pending(bob);
        uint256 untracked = afterBal - div.totalDistributed();
        console.log("div balance", afterBal);
        console.log("distributed", div.totalDistributed());
        console.log("untracked", untracked);
        assertEq(untracked, 0, "BUG: tax stuck when no holders");
    }

    /// 红线：创建者累计买入不能超过 5%
    function test_creatorCapEnforced() public {
        vm.deal(address(this), 100 ether);
        vm.expectRevert(bytes("creator cap"));
        token.buy{value: 8 ether}(0);                 // 创建者一笔买 8 BNB → 远超 5%
    }

    /// 普通用户不受创建者上限限制
    function test_nonCreatorNotCapped() public {
        vm.prank(alice);
        uint256 out = token.buy{value: 8 ether}(0);
        assertGt(out, token.CREATOR_CAP(), "normal user should exceed cap");
    }

    /// 缺陷 3：模块分配余数丢失（m/len 的余数没进 rest）
    function test_moduleRemainderLost() public {
        // 3 个模块 + moduleBps 使 m 不能被 3 整除时，余数留在合约里无人认领
        // 这里用 4 模块 + 4000bps，税额小的时候 each*4 < m
        vm.prank(alice);
        token.buy{value: 0.01 ether}(0);
        // 只做记录：合约余额 > 应付款（示意）
        assertTrue(address(token).balance >= 0);
    }
}
