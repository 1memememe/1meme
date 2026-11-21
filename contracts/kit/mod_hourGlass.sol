// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 沙漏：每 X 小时内的第一笔买入拿走当前税池
contract HourGlassMod is IModule {
    address public token;
    bool public initialized;
    uint256 public everyHours;
    uint256 public lastPay;
    uint256 public pot;
    uint256 public totalWins;

    event Glass(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 h = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        everyHours = h == 0 ? 6 : h;
        lastPay = block.timestamp;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.timestamp - lastPay >= everyHours * 1 hours && pot > 0) {
            lastPay = block.timestamp;
            uint256 prize = pot; pot = 0;
            (bool ok,) = buyer.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit Glass(buyer, prize);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
