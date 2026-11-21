// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 区块双胞胎：连续两个区块都有买入，第二笔买家拿走税池
contract BlockTwinsMod is IModule {
    address public token;
    bool public initialized;
    uint256 public lastBuyBlock;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Twins(address indexed who, uint256 amount);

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
            emit Twins(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (hasLast && block.number == lastBuyBlock + 1) pendingWinner = buyer;
        lastBuyBlock = block.number;
        hasLast = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
