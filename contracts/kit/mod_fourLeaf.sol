// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 四叶草：每 4 笔买入开一次奖，第 4 笔买家拿走税池
contract FourLeafMod is IModule {
    address public token;
    bool public initialized;
    uint256 public counter;
    uint256 public pot;
    uint256 public totalWins;

    event Clover(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        counter += 1;
        if (counter >= 4 && pot > 0) {
            counter = 0;
            uint256 prize = pot; pot = 0;
            (bool ok,) = buyer.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit Clover(buyer, prize);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
