// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运时间戳：买入时 block.timestamp 末位等于 N → 返税
contract LuckyTimestampMod is IModule {
    address public token;
    bool public initialized;
    uint256 public face;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Tick(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 f = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        face = f > 9 ? 9 : f;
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
            emit Tick(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.timestamp % 10 == face) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
