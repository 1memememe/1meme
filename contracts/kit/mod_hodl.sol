// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 佛系彩蛋：连续 N 笔都是卖出之后的第一笔买入，税池返还给该买家
contract HodlMod is IModule {
    address public token;
    bool public initialized;
    uint256 public need;
    uint256 public sellStreak;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Hodl(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        need = n == 0 ? 3 : n;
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
            emit Hodl(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (sellStreak >= need) pendingWinner = buyer;
        sellStreak = 0;
    }

    function onSell(address, uint256, uint256) external override onlyToken {
        sellStreak += 1;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
