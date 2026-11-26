// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {HolderRankMod} from "../kit/mod_holderRank.sol";
import {ModProxy} from "../kit/ModProxy.sol";

contract DemoToken is KernelBase {
    constructor(address[] memory mods, KernelBase.P memory p, address router_)
        KernelBase("Demo", "DEMO", "{}", msg.sender, address(0xBEEF), router_, p, mods) {}
}

contract BadMod { fallback() external payable { revert("boom"); } }

contract MockRouterK {
    bool public called; address public lastTo;
    function addLiquidityETH(address, uint256, uint256, uint256, address to, uint256)
        external payable returns (uint256, uint256, uint256)
    { called = true; lastTo = to; return (0, msg.value, msg.value); }
}

contract KitKernelTest is Test, KitHelper {
    ModProxy rank; DemoToken token; MockRouterK router;
    address alice = address(0xA11CE);

    function setUp() public {
        vm.deal(alice, 100 ether);
        router = new MockRouterK();
        // 模块的 onlyToken 校验需要知道代币地址：用 CREATE 地址预测
        address tokenAddr = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 2);   // impl + proxy 两个 CREATE
        rank = new ModProxy(address(new HolderRankMod()), tokenAddr, "");
        address[] memory mods = new address[](1);
        mods[0] = address(rank);
        token = new DemoToken(mods, P(300, 500, 15 ether, 1000, 0, 0, 0, 0, 0, 0, 0, 0, 0), address(router));
        assertEq(address(token), tokenAddr, "token addr");
    }

    function test_redLinesStatic() public view {
        assertEq(token.buyTaxBps(), 300);
        assertEq(token.sellTaxBps(), 500);
        assertEq(token.TOTAL(), 1_000_000_000e18);
        assertEq(token.MAX_TAX_BPS(), 1000);
    }

    function test_hookFiresOnBuy() public {
        vm.prank(alice);
        assertGt(token.buy{value: 1 ether}(0), 0);
        assertEq(HolderRankMod(payable(address(rank))).buys(alice), 1);
    }

    function test_badModuleDoesNotBrick() public {
        BadMod bad = new BadMod();
        // t2 自己的排行模块（onlyToken 校验按 token 隔离）
        address t2Addr = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 2);   // impl + proxy
        ModProxy rank2 = new ModProxy(address(new HolderRankMod()), t2Addr, "");
        address[] memory mods = new address[](2);
        mods[0] = address(bad); mods[1] = address(rank2);
        DemoToken t2 = new DemoToken(mods, P(300, 500, 15 ether, 1000, 0, 0, 0, 0, 0, 0, 0, 0, 0), address(router));
        assertEq(address(t2), t2Addr, "t2 addr");
        vm.prank(alice);
        uint256 out = t2.buy{value: 1 ether}(0);
        assertGt(out, 0);
        vm.prank(alice);
        assertGt(t2.sell(out / 2, 0), 0);
        assertEq(HolderRankMod(payable(address(rank2))).buys(alice), 1);
    }

    function test_gradRevertsLoudlyWhenRouterFails() public {
        // 路由调用失败 → 毕业买入必须整个 revert（否则 gas 估算会低估，毕业永远静默失败）
        address tokenAddr2 = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 1);
        ModProxy rank3 = new ModProxy(address(new HolderRankMod()), tokenAddr2, "");
        address[] memory mods2 = new address[](1);
        mods2[0] = address(rank3);
        BadMod badRouter = new BadMod();   // fallback 必 revert
        DemoToken t4 = new DemoToken(mods2, P(0, 0, 0.001 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0), address(badRouter)); // 坏路由
        vm.prank(alice);
        vm.expectRevert(bytes("grad failed"));
        t4.buy{value: 0.0015 ether}(0);   // net 0.001485 ≥ 0.001 毕业线
    }

    function test_lpGoesToDead() public {
        address[] memory mods = new address[](0);
        DemoToken t3 = new DemoToken(mods, P(300, 500, 0.05 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0), address(router));
        vm.prank(alice);
        t3.buy{value: 0.2 ether}(0);
        assertTrue(t3.graduated());
        assertEq(router.lastTo(), address(0xdEaD));
    }
}
