// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 六六大顺：每 66 笔买入开一次奖，第 66 笔买家拿走税池
contract SixtySixMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public counter;
    uint256 public pot;
    uint256 public totalWins;

    event SixSix(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = n == 0 ? 66 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        counter += 1;
        if (counter >= every && pot > 0) {
            counter = 0;
            uint256 prize = pot; pot = 0;
            (bool ok,) = buyer.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit SixSix(buyer, prize);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
