// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 沉睡彩蛋：连续 X 个区块没有买入后，下一笔买入把税池退给该买家
contract DormantEggMod is IModule {
    address public token;
    bool public initialized;
    uint256 public gap;
    uint256 public lastBuyBlock;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Egg(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 g = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        gap = g == 0 ? 10 : g;
        lastBuyBlock = block.number;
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
            emit Egg(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.number - lastBuyBlock >= gap) pendingWinner = buyer;
        lastBuyBlock = block.number;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
