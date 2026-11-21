// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 镜像交易：连续两笔买入金额完全相同 → 第二笔买家返税
contract MirrorTradeMod is IModule {
    address public token;
    bool public initialized;
    uint256 public lastPaid;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Mirror(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 铁律：单次最多发税池 30%
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Mirror(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (hasLast && paid == lastPaid) pendingWinner = buyer;
        lastPaid = paid;
        hasLast = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
