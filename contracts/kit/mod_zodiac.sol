// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 生肖彩蛋：当年生肖与设定生肖一致时买入 → 返税
/// 以 2024 龙年为基准：生肖序号 = (year - 2024) mod 12，0=龙 1=蛇 2=马 … 11=兔
contract ZodiacMod is IModule {
    address public token;
    bool public initialized;
    uint256 public zodiacNo;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Zodiac(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 z = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        zodiacNo = z > 11 ? 11 : z;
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
            emit Zodiac(w, prize);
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
        uint256 z = (yy + 12 - 2024) % 12;   // 保证非负
        if (z == zodiacNo) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
