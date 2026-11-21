// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 恐慌救市：任何人可触发 panic()，把税池发给最近一次买入的买家
contract PanicButtonMod is IModule {
    address public token;
    bool public initialized;
    address public lastBuyer;
    uint256 public pot;
    uint256 public totalPanics;
    uint256 public lastPanicAt;

    event Panic(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken { lastBuyer = buyer; }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    function panic() external {
        if (lastPanicAt != 0 && block.timestamp < lastPanicAt + 1 days) return;   // 24h 冷却，防无限刷
        if (lastBuyer == address(0) || pot == 0) return;
        address w = lastBuyer;
        uint256 prize = pot; pot = 0;
        (bool ok,) = w.call{value: prize}("");
        if (!ok) pot = prize;
        totalPanics += 1;
        lastPanicAt = block.timestamp;
        emit Panic(w, prize);
    }

    receive() external payable {}
}
