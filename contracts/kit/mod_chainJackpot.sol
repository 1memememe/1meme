// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 连环开奖：同一买家连续买入 N 次触发，税池发给该买家
contract ChainJackpotMod is IModule {
    address public token;
    bool public initialized;
    uint256 public streakNeed;
    mapping(address => uint256) public streak;
    address public lastBuyer;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalWins;

    event ChainHit(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        streakNeed = n == 0 ? 3 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit ChainHit(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (buyer == lastBuyer) { streak[buyer] += 1; } else { streak[buyer] = 1; }
        lastBuyer = buyer;
        if (streak[buyer] >= streakNeed) { pendingWinner = buyer; streak[buyer] = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
