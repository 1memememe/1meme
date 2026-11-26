// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {KernelBase} from "../kit/KernelBase.sol";

/// 测试辅助：构造内核参数
abstract contract KitHelper {
    function P(
        uint16 buyTax, uint16 sellTax, uint256 grad, uint16 moduleBps,
        uint16 transferTax, uint16 maxTx, uint16 maxWallet,
        uint16 snipeBlocks, uint256 snipeMaxWei,
        uint16 referralBps, uint16 cliff, uint16 vest, uint64 wlUntil
    ) internal pure returns (KernelBase.P memory p) {
        address[] memory r = new address[](0);
        uint16[] memory sh = new uint16[](0);
        uint16[] memory ms = new uint16[](0);
        p = KernelBase.P({
            buyTaxBps: buyTax, sellTaxBps: sellTax, transferTaxBps: transferTax,
            decayDays: 0, progTaxEndBps: 0, holdDays: 0, holdDiscountBps: 0,
            maxTxBps: maxTx, maxWalletBps: maxWallet,
            snipeBlocks: snipeBlocks, snipeMaxWei: snipeMaxWei,
            referralBps: referralBps, moduleBps: moduleBps,
            cliffDays: cliff, vestDays: vest, vestBps: 10000, whitelistUntil: wlUntil,
            gradTarget: grad, recips: r, shares: sh,
            moduleShares: ms, lpBps: 0, burnBps: 0, rampDays: 0, rampStartBps: 0,
            nftGate: address(0), burnAtQuote: 0, burnAtBps: 0
        });
    }

    function withRecips(KernelBase.P memory p, address[] memory r, uint16[] memory sh)
        internal pure returns (KernelBase.P memory)
    {
        p.recips = r; p.shares = sh; return p;
    }
}
