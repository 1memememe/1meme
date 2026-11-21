// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 夜猫子返税：UTC 0-6 点买入，税池返还给该买家
contract NightOwlMod is IModule {
    address public token;
    bool public initialized;
    uint256 public startHour;   // 默认 0
    uint256 public endHour;     // 默认 6
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Owl(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        token = t;
        if (data.length >= 64) {
            (uint256 s, uint256 e) = abi.decode(data, (uint256, uint256));
            startHour = s > 23 ? 23 : s;
            endHour = e > 23 ? 23 : e;
        } else {
            startHour = 0;
            endHour = 6;
        }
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
            emit Owl(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 h = (block.timestamp / 1 hours) % 24;
        if (startHour <= endHour) {
            if (h >= startHour && h < endHour) pendingWinner = buyer;
        } else {
            if (h >= startHour || h < endHour) pendingWinner = buyer;   // 跨午夜
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
