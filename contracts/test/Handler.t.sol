// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CloneHelper} from "./CloneHelper.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 随机操作器：只做合法动作，记录"买了却卖不掉"的次数
contract Handler is Test, CloneHelper {
    CurveTokenV5 public token;
    address public actor;
    uint256 public buys;
    uint256 public sells;
    uint256 public failedSells;      // 买了之后卖不掉 = 貔貅苗头
    uint256 public claimTries;
    bytes public lastRevert;
    uint256 public lastSellAmt;
    uint256 public lastBalBefore;

    constructor(CurveTokenV5 _t, address _a) {
        token = _t;
        actor = _a;
    }

    function buy(uint96 amount) external {
        amount = uint96(bound(amount, 1e13, 0.2 ether));
        vm.deal(actor, amount + 1 ether);
        vm.prank(actor);
        token.buy{value: amount}(0);
        buys++;
    }

    function sell(uint96 portion) external {
        uint256 bal = token.balanceOf(actor);
        if (bal == 0) return;
        uint256 amt = bound(portion, 1, bal);
        lastSellAmt = amt;
        lastBalBefore = token.balanceOf(actor);
        vm.prank(actor);
        try token.sell(amt, 0) {
            sells++;
        } catch (bytes memory reason) {
            failedSells++;
            lastRevert = reason;
        }
    }

    function claim() external {
        vm.prank(actor);
        try token.claimDividend() { claimTries++; } catch {}
    }

    function transferOut(uint96 portion) external {
        uint256 bal = token.balanceOf(actor);
        if (bal == 0) return;
        uint256 amt = bound(portion, 1, bal);
        vm.prank(actor);
        token.transfer(address(0xBEEF), amt);
    }
}
