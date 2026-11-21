// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 节日彩蛋：元旦、春节、圣诞等指定月日买入，税池返还给该买家
contract HolidayEggMod is IModule {
    address public token;
    bool public initialized;
    uint256 public month;
    uint256 public day_;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Holiday(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 mo, uint256 dy) = abi.decode(data, (uint256, uint256));
            month = mo; day_ = dy;
        } else {
            month = 1; day_ = 1;   // 默认元旦
        }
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
            emit Holiday(w, prize);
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
        uint256 mo = 0; uint256 dy = 0;
        for (uint256 i = 0; i < 12; i++) {
            uint256 len = mlen[i] + ((i == 1 && isLeap) ? 1 : 0);
            if (a < len) { mo = i + 1; dy = a + 1; break; }
            a -= len;
        }
        if (mo == month && dy == day_) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
