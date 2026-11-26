// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {KitHelper} from "./KitHelper.sol";
import {KernelBase} from "../kit/KernelBase.sol";

contract FToken is KernelBase {
    constructor(KernelBase.P memory p) KernelBase("F", "F", "{}", msg.sender, address(0xBEEF),
        address(0x10ED43C718714eb63d5aA57B78B54704E256024E), p, _none()) {}
    function _none() internal pure returns (address[] memory a) { a = new address[](0); }
}

/// 新增内核功能测试：白名单 / 转让税 / 推荐返佣 / 释放 / 多接收人
contract KitFeaturesTest is Test, KitHelper {
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public { vm.deal(alice, 100 ether); vm.deal(bob, 100 ether); vm.deal(address(this), 100 ether); }

    /// 白名单：预售期内非白名单不能买，加白后可以
    function test_whitelist() public {
        FToken t = new FToken(P(300, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, uint64(block.timestamp + 1 hours)));
        vm.prank(alice);
        vm.expectRevert(bytes("not whitelisted"));
        t.buy{value: 0.1 ether}(0);

        address[] memory who = new address[](1); who[0] = alice;
        t.setWhitelist(who, true);
        vm.prank(alice);
        assertGt(t.buy{value: 0.1 ether}(0), 0);
    }

    /// 转让税：钱包转钱包被抽税，接收方少收，黑洞增加
    function test_transferTax() public {
        FToken t = new FToken(P(0, 0, 15 ether, 0, 500, 0, 0, 0, 0, 0, 0, 0, 0)); // 5%
        vm.prank(alice);
        t.buy{value: 1 ether}(0);
        uint256 bal = t.balanceOf(alice);
        uint256 half = bal / 2;
        uint256 deadBefore = t.balanceOf(address(0xdEaD));
        vm.prank(alice);
        t.transfer(bob, half);
        assertEq(t.balanceOf(bob), half - half * 500 / 10000, "net wrong");
        assertGt(t.balanceOf(address(0xdEaD)), deadBefore, "no tax burned");
    }

    /// 推荐返佣：推荐人收到税的一部分
    function test_referral() public {
        FToken t = new FToken(P(500, 500, 15 ether, 0, 0, 0, 0, 0, 0, 300, 0, 0, 0)); // 3% 返佣
        vm.prank(alice);
        t.buyWithRef{value: 1 ether}(0, bob);
        assertGt(bob.balance, 0, "referrer not paid");
    }

    /// 团队释放：悬崖期内领不到，之后线性解锁
    function test_vesting() public {
        FToken t = new FToken(P(300, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 2, 10, 0)); // cliff 2 天 + 释放 10 天
        t.creatorBuy{value: 0.2 ether}(0);    // 创建者首买（受 5% 上限约束）
        assertGt(t.vestTotal(), 0, "no vest");
        assertEq(t.claimVested(), 0, "should be locked during cliff");

        vm.warp(block.timestamp + 3 days);
        assertGt(t.claimVested(), 0, "should unlock after cliff");

        vm.warp(block.timestamp + 20 days);
        uint256 rest = t.claimVested();
        assertGt(rest, 0, "rest should unlock");
        assertEq(t.vestClaimed(), t.vestTotal(), "all vested");
    }

    /// 释放比例 100%：创建者首买后自己余额为 0（全部锁仓）
    function test_vestLocksAll() public {
        FToken t = new FToken(P(300, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 0, 10, 0));
        t.creatorBuy{value: 0.2 ether}(0);
        assertEq(t.balanceOf(address(this)), 0, "should be fully locked");
        assertGt(t.vestTotal(), 0, "nothing vested");
    }

    /// 白名单关闭后不能继续设置
    function test_whitelistClosedAfterDeadline() public {
        FToken t = new FToken(P(300, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, uint64(block.timestamp + 1 hours)));
        vm.warp(block.timestamp + 2 hours);
        address[] memory who = new address[](1); who[0] = alice;
        vm.expectRevert(bytes("whitelist closed"));
        t.setWhitelist(who, true);
    }

    /// 多接收人：税按份额分给指定地址
    function test_recips() public {
        address[] memory r = new address[](2);
        r[0] = bob; r[1] = address(0xCAFE);
        uint16[] memory sh = new uint16[](2);
        sh[0] = 7000; sh[1] = 3000;
        KernelBase.P memory p = P(500, 500, 15 ether, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        p = withRecips(p, r, sh);
        FToken t = new FToken(p);

        vm.prank(alice);
        t.buy{value: 1 ether}(0);
        assertGt(bob.balance, 0, "recip0 not paid");
        assertGt(address(0xCAFE).balance, 0, "recip1 not paid");
    }
}
