// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CloneHelper} from "./CloneHelper.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 拒收 BNB 的合约（模拟恶意/错误接收地址）
contract Rejector {
    // 没有 receive/fallback → 收 BNB 会 revert
}

/// 毕业时一定失败的路由
contract BadRouter {
    fallback() external payable { revert("nope"); }
}

/// V17：不因外部方失败而让用户被套（防貔貅加固）
contract CurveTokenV17Test is Test, CloneHelper {
    address platform = address(0xBEEF);
    address creator = address(0xCAFE);
    address alice = address(0xA11CE);

    function _cfg(address recip, address router, uint256 grad)
        internal pure returns (CurveTokenV5.Cfg memory cfg)
    {
        address[] memory r = new address[](1);
        r[0] = recip;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        cfg = CurveTokenV5.Cfg({
            buyTaxBps: 500, sellTaxBps: 500, decayDays: 0, maxTxBps: 0, maxWalletBps: 0,
            snipeBlocks: 0, snipeMaxWei: 0, buybackBps: 0, dividendBps: 0, jackpotBps: 0,
            burnBps: 0, lpBps: 0, creatorBps: 0, referralBps: 1000, cliffDays: 0, lockLpDays: 0,
            router: router, progTaxEndBps: 0, burnAtQuote: 0, burnAtBps: 0,
            holdDiscountDays: 0, holdDiscountBps: 0, transferTaxBps: 0, rampDays: 0, rampStartBps: 0,
            nftGate: address(0), whitelistUntil: 0,
            jackpotEvery: 0, vestDays: 0, gradTarget: grad, recips: r, shares: sh
        });
    }

    function setUp() public { vm.deal(alice, 100 ether); }

    /// 接收方拒收 BNB：买和卖都必须照常成功（旧版会 revert → 貔貅）
    function test_rejectingRecipientDoesNotBrick() public {
        Rejector bad = new Rejector();
        vm.prank(creator);
        CurveTokenV5 t = _clone("R", "R", "{}", creator, platform, address(0), _cfg(address(bad), address(0), 15 ether));

        // 推荐人设为拒收地址：推荐返佣付不出去 → 应转入 lpReserve 而非 revert
        vm.prank(alice);
        uint256 got = t.buyWithRef{value: 0.1 ether}(0, address(bad));
        assertGt(got, 0, "buy failed");
        assertGt(t.lpReserve(), 0, "failed pay should go to lpReserve");

        vm.prank(alice);
        uint256 out = t.sell(got / 2, 0);
        assertGt(out, 0, "sell failed");
    }

    /// 毕业建池失败：不能 revert，曲线继续可交易，graduated 保持 false
    function test_gradFailureKeepsTradable() public {
        BadRouter br = new BadRouter();
        vm.prank(creator);
        CurveTokenV5 t = _clone("G", "G", "{}", creator, platform, address(0), _cfg(platform, address(br), 0.05 ether));

        vm.prank(alice);
        t.buy{value: 0.1 ether}(0);          // 触发毕业，但路由失败
        assertFalse(t.graduated(), "should not be graduated");

        vm.prank(alice);
        uint256 out = t.sell(1000e18, 0);     // 仍然能卖
        assertGt(out, 0, "sell should still work");
    }
}
