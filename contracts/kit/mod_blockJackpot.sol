// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 区块杰克：每 N 个区块内的第一笔买入拿走当前税池
contract BlockJackpotMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public lastPay;
    uint256 public pot;
    uint256 public totalWins;

    event BlockJack(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = n == 0 ? 100 : n;
        lastPay = block.number;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.number - lastPay >= every && pot > 0) {
            lastPay = block.number;
            uint256 prize = pot; pot = 0;
            (bool ok,) = buyer.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit BlockJack(buyer, prize);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
