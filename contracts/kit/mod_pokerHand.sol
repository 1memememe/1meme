// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 扑克牌型：买入金额（wei）前两位是对子（相同）或顺子（连续）→ 返税
contract PokerHandMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Poker(address indexed who, uint256 amount);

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
            emit Poker(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        uint256 x = paid;
        uint256 digits = 0;
        uint256 tmp = x;
        while (tmp >= 10) { tmp /= 10; digits += 1; }
        if (digits == 0) return;
        uint256 first = tmp;
        uint256 second = (x / (10 ** (digits - 1))) % 10;
        if (first == second) { pendingWinner = buyer; return; }                       // 对子
        if (first + 1 == second || second + 1 == first) { pendingWinner = buyer; }     // 顺子（相邻）
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
