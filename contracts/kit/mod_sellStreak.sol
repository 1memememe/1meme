// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 卖出连击：连续 N 笔卖出，第 N 笔的卖家拿走税池
contract SellStreakMod is IModule {
    address public token;
    bool public initialized;
    uint256 public need;
    uint256 public streak;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Streak(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        need = n == 0 ? 5 : n;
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
            emit Streak(w, prize);
        }
    }

    function onBuy(address, uint256, uint256) external override onlyToken { streak = 0; }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        streak += 1;
        if (streak >= need) { pendingWinner = seller; streak = 0; }
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
