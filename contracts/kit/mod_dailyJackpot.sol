// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 每日开奖：每天第一次买入时，把昨天的税池发给昨天最后一位买家
contract DailyJackpotMod is IModule {
    address public token;
    bool public initialized;
    uint256 public day;
    address public lastBuyer;
    uint256 public pot;
    uint256 public totalWins;

    event Daily(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        day = block.timestamp / 1 days;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 d = block.timestamp / 1 days;
        if (d > day) {
            if (lastBuyer != address(0) && pot > 0) {
                address w = lastBuyer;
                uint256 prize = pot; pot = 0;
                (bool ok,) = w.call{value: prize}("");
                if (!ok) pot = prize;
                totalWins += 1;
                emit Daily(w, prize);
            }
            day = d;
        }
        lastBuyer = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
