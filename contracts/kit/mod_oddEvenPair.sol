// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 奇偶配对：上一笔在奇数块、这一笔在偶数块买入，本笔买家拿税池
contract OddEvenPairMod is IModule {
    address public token;
    bool public initialized;
    bool public lastWasOdd;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Pair(address indexed who, uint256 amount);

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
            emit Pair(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        bool odd = block.number % 2 == 1;
        if (hasLast && lastWasOdd && !odd) pendingWinner = buyer;   // 奇 → 偶
        lastWasOdd = odd;
        hasLast = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
