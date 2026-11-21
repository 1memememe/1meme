// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 山头之王：每次买入都登顶成为"山王"；毕业时最后一位山王拿走全部奖池
contract KingOfHillMod is IModule {
    address public token;
    bool public initialized;
    address public king;
    uint256 public pot;
    bool public paidOut;

    event King(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken { king = buyer; }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || king == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = king.call{value: amt}("");
        if (!ok) pot = amt;
        emit King(king, amt);
    }

    receive() external payable {}
}
