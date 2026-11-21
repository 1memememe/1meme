// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 奇偶小时对：上一笔在偶数小时、这一笔在奇数小时买入，本笔买家返税
contract OddEvenHourMod is IModule {
    address public token;
    bool public initialized;
    bool public lastEven;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event HourPair(address indexed who, uint256 amount);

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
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit HourPair(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        bool even = (block.timestamp / 1 hours) % 2 == 0;
        if (hasLast && lastEven && !even) pendingWinner = buyer;   // 偶 → 奇
        lastEven = even;
        hasLast = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
