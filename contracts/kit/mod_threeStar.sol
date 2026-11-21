// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 三星连珠：连续 3 个不同买家买入（无卖出打断），第 3 位买家拿走税池
contract ThreeStarMod is IModule {
    address public token;
    bool public initialized;
    address[3] public row;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event ThreeStar(address indexed who, uint256 amount);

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
            totalHits += 1;
            emit ThreeStar(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (buyer == row[0] || buyer == row[1] || buyer == row[2]) return;
        row[0] = row[1]; row[1] = row[2]; row[2] = buyer;
        if (row[0] != address(0) && row[1] != address(0)) { pendingWinner = buyer; row[0] = address(0); row[1] = address(0); row[2] = address(0); }
    }

    function onSell(address, uint256, uint256) external override onlyToken {
        // 卖出打断连珠
        row[0] = address(0); row[1] = address(0); row[2] = address(0);
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
