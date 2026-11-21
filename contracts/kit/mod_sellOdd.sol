// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 奇卖彩蛋：第奇数笔卖出（第 1、3、5…笔）→ 返税
contract SellOddMod is IModule {
    address public token;
    bool public initialized;
    uint256 public counter;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event OddSell(address indexed who, uint256 amount);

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
            emit OddSell(w, prize);
        }
    }

    function onBuy(address, uint256, uint256) external override onlyToken {}

    function onSell(address seller, uint256, uint256) external override onlyToken {
        counter += 1;
        if (counter % 2 == 1) pendingWinner = seller;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
