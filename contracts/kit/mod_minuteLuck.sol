// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 分钟彩蛋：买入时分钟数等于 N → 返税
contract MinuteLuckMod is IModule {
    address public token;
    bool public initialized;
    uint256 public minute;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Minute(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 m = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        minute = m > 59 ? 59 : m;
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
            emit Minute(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if ((block.timestamp / 60) % 60 == minute) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
