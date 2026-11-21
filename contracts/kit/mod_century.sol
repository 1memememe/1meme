// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 世纪彩蛋：年份以 00 结尾（如 2100）那一年买入 → 返税
contract CenturyMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Century(address indexed who, uint256 amount);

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
            emit Century(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 daysSince = block.timestamp / 1 days;
        uint256 a = daysSince;
        uint256 yy = 1970;
        while (true) {
            uint256 ylen = 365 + ((yy % 4 == 0 && yy % 100 != 0) || yy % 400 == 0 ? 1 : 0);
            if (a < ylen) break;
            a -= ylen;
            yy += 1;
        }
        if (yy % 100 == 0) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
