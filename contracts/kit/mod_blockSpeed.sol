// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 快枪手：与上一笔买入的区块间隔 ≤ N 时，本笔买家拿走税池
contract BlockSpeedMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxGap;
    uint256 public lastBlock;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Speed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 g = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        maxGap = g == 0 ? 3 : g;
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
            emit Speed(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (hasLast && block.number - lastBlock <= maxGap) pendingWinner = buyer;
        lastBlock = block.number;
        hasLast = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
