// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 游戏之夜：每周五 20:00-24:00（UTC）买入，税池返还给该买家
contract GameNightMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event GameNight(address indexed who, uint256 amount);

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
            emit GameNight(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        // 1970-01-01 是周四；wd 0=周日 … 5=周五
        uint256 wd = ((block.timestamp / 1 days) + 4) % 7;
        uint256 h = (block.timestamp / 1 hours) % 24;
        if (wd == 5 && h >= 20 && h < 24) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
