// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 两百笔大奖：第 200 笔买入触发，拿走整个税池（仅一次）
contract Milestone200Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public counter;
    bool public paidOut;
    address public pendingWinner;
    uint256 public pot;

    event TwoHundred(address indexed who, uint256 amount);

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
            emit TwoHundred(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        counter += 1;
        if (counter == 200 && !paidOut) { paidOut = true; pendingWinner = buyer; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
