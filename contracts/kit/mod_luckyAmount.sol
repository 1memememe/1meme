// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运金额区间：买入金额落在 [lo, hi] 区间时，税池返还给该买家
contract LuckyAmountMod is IModule {
    address public token;
    bool public initialized;
    uint256 public lo;
    uint256 public hi;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Range(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 l, uint256 h) = abi.decode(data, (uint256, uint256));
            lo = l;
            hi = h == 0 ? l : h;
        } else {
            lo = 0.01 ether;
            hi = 0.05 ether;
        }
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 审计：单次最多拿池子 30%，池子不被一次性掏空
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Range(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid >= lo && paid <= hi) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
