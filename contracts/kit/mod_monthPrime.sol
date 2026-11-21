// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 质数月：月份是质数（2/3/5/7/11 月）买入，税池返还给该买家
contract MonthPrimeMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event MonthPrime(address indexed who, uint256 amount);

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
            emit MonthPrime(w, prize);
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
        uint8[12] memory mlen = [31,28,31,30,31,30,31,31,30,31,30,31];
        bool isLeap = (yy % 4 == 0 && yy % 100 != 0) || yy % 400 == 0;
        uint256 mo = 0;
        for (uint256 i = 0; i < 12; i++) {
            uint256 len = mlen[i] + ((i == 1 && isLeap) ? 1 : 0);
            if (a < len) { mo = i + 1; break; }
            a -= len;
        }
        if (mo == 2 || mo == 3 || mo == 5 || mo == 7 || mo == 11) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
