// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运时段：在指定小时内买入，税池全退给该买家（当天/每小时可多次）
contract LuckyHourMod is IModule {
    address public token;
    bool public initialized;
    uint256 public hour;        // 0-23
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalWins;

    event HourHit(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 h = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        hour = h > 23 ? 23 : h;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit HourHit(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if ((block.timestamp / 1 hours) % 24 == hour) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
