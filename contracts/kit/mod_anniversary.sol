// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 周年纪念：发币满 N 天后的第一笔买入，税池返还给该买家（触发一次后重新计）
contract AnniversaryMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public lastEgg;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Anniversary(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = (d == 0 ? 30 : d) * 1 days;
        lastEgg = block.timestamp;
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
            emit Anniversary(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.timestamp >= lastEgg + every) {
            pendingWinner = buyer;
            lastEgg = block.timestamp;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
