// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5} from "../LaunchpadV18.sol";
import {Handler} from "./Handler.t.sol";

/// 不死鸟：任意模块组合 + 任意操作序列，都不能破坏红线
import {CloneHelper} from "./CloneHelper.sol";

contract CurveTokenV5Invariants is Test, CloneHelper {
    CurveTokenV5 token;
    Handler handler;
    address platform = address(0xBEEF);
    address alice = address(0xA11CE);

    uint16 constant BUY_TAX = 300;
    uint16 constant SELL_TAX = 500;

    function setUp() public {
        vm.deal(alice, 100 ether);

        address[] memory recips = new address[](2);
        recips[0] = platform;
        recips[1] = address(0xdEaD);
        uint16[] memory shares = new uint16[](2);
        shares[0] = 6000;
        shares[1] = 4000;

        CurveTokenV5.Cfg memory cfg = CurveTokenV5.Cfg({
            buyTaxBps: BUY_TAX,
            sellTaxBps: SELL_TAX,
            decayDays: 0,
            maxTxBps: 0,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: 3000,
            dividendBps: 3000,
            jackpotBps: 1000,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
            referralBps: 0,
            cliffDays: 0,
            lockLpDays: 0,
            router: address(0),
            progTaxEndBps: 0,
            burnAtQuote: 0,
            burnAtBps: 0,
            holdDiscountDays: 0,
            holdDiscountBps: 0,
            transferTaxBps: 0,
            rampDays: 0,
            rampStartBps: 0,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 10,
            vestDays: 0,
            gradTarget: 15 ether,
            recips: recips,
            shares: shares
        });

        vm.prank(alice);
        token = _clone("Inv", "INV", "{}", alice, platform, address(0), cfg);

        handler = new Handler(token, alice);
        targetContract(address(handler));
    }

    function invariant_neverHoneypot() public view {
        // 只要买过，卖出失败次数必须为 0
        if (handler.buys() > 0 && handler.failedSells() > 0) {
            (bool ok, bytes memory reason) = address(handler).staticcall(abi.encodeWithSignature("lastRevert()"));
            if (ok) {
                string memory msgStr = _decode(reason);
                revert(string.concat("SELL BLOCKED: ", msgStr));
            }
            revert("SELL BLOCKED");
        }
    }

    function _decode(bytes memory data) internal pure returns (string memory) {
        // lastRevert() 返回 abi 编码的 bytes（即 revert data 本身）
        if (data.length < 68) return "unknown";
        bytes memory raw;
        assembly { raw := add(data, 0x44) }
        // raw 已经是 Error(string) 的 data：0x08c379a0 + offset + len + text
        if (raw.length < 68) return "unknown";
        bytes4 sel;
        assembly { sel := mload(add(raw, 0x20)) }
        if (sel != 0x08c379a0) return "non-string revert";
        string memory out;
        assembly {
            let strLen := mload(add(raw, 0x44))
            out := add(raw, 0x64)
            mstore(out, strLen)
        }
        return out;
    }

    function invariant_supply() public view {
        assertEq(token.totalSupply(), token.TOTAL(), "supply changed");
    }

    function invariant_tax() public view {
        assertEq(token.buyTaxBps(), BUY_TAX);
        assertEq(token.sellTaxBps(), SELL_TAX);
    }

    function invariant_solvent() public view {
        assertGe(address(token).balance + 1e6, token.realQuote() + token.divPool(), "insolvent");
    }
}

/// 模块组合矩阵：不同配置下买卖都必须正常
contract CurveTokenV5Matrix is Test, CloneHelper {
    address platform = address(0xBEEF);
    address alice = address(0xA11CE);

    function _deploy(uint16 bt, uint16 st, uint16 decay, uint16 bb, uint16 dv, uint16 jp, uint16 maxTx, uint16 vest)
        internal returns (CurveTokenV5 t)
    {
        address[] memory recips = new address[](1);
        recips[0] = platform;
        uint16[] memory shares = new uint16[](1);
        shares[0] = 10000;
        CurveTokenV5.Cfg memory cfg = CurveTokenV5.Cfg({
            buyTaxBps: bt,
            sellTaxBps: st,
            decayDays: decay,
            maxTxBps: maxTx,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: bb,
            dividendBps: dv,
            jackpotBps: jp,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
            referralBps: 0,
            cliffDays: 0,
            lockLpDays: 0,
            router: address(0),
            progTaxEndBps: 0,
            burnAtQuote: 0,
            burnAtBps: 0,
            holdDiscountDays: 0,
            holdDiscountBps: 0,
            transferTaxBps: 0,
            rampDays: 0,
            rampStartBps: 0,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 5,
            vestDays: vest,
            gradTarget: 15 ether,
            recips: recips,
            shares: shares
        });
        vm.prank(alice);
        t = _clone("M", "M", "{}", alice, platform, address(0), cfg);
        vm.deal(alice, 10 ether);
    }

    /// 6 种典型组合 × 买 → 卖 全流程
    function testMatrix() public {
        uint16[6] memory bts = [uint16(0), 100, 300, 500, 1000, 300];
        uint16[6] memory sts = [uint16(0), 100, 300, 500, 1000, 500];
        uint16[6] memory bbs = [uint16(0), 3000, 5000, 10000, 0, 3000];
        uint16[6] memory dvs = [uint16(0), 3000, 5000, 0, 10000, 3000];
        uint16[6] memory jps = [uint16(0), 1000, 0, 0, 0, 1000];

        for (uint256 i = 0; i < 6; i++) {
            CurveTokenV5 t = _deploy(bts[i], sts[i], 0, bbs[i], dvs[i], jps[i], 0, 0);
            vm.prank(alice);
            t.buy{value: 0.01 ether}(0);
            uint256 bal = t.balanceOf(alice);
            assertGt(bal, 0, "matrix: buy failed");
            vm.prank(alice);
            t.sell(bal, 0);
            assertEq(t.balanceOf(alice), 0, "matrix: sell failed");
            assertEq(t.totalSupply(), t.TOTAL(), "matrix: supply changed");
        }
    }

    /// 带限制的组合：单笔上限 / 释放 / 衰减
    function testMatrix_withLimits() public {
        uint16[3] memory decay = [uint16(7), 30, 0];
        uint16[3] memory maxTx = [uint16(100), 500, 0];
        uint16[3] memory vest  = [uint16(30), 0, 365];
        for (uint256 i = 0; i < 3; i++) {
            CurveTokenV5 t = _deploy(300, 500, decay[i], 3000, 3000, 0, maxTx[i], vest[i]);
            vm.prank(alice);
            t.buy{value: 0.005 ether}(0);
            uint256 bal = t.balanceOf(alice);
            assertGt(bal, 0, "limits: buy failed");
            vm.prank(alice);
            t.sell(bal / 2, 0);
            assertEq(t.totalSupply(), t.TOTAL());
        }
    }
}
