// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运买家：第 N 位注册买家（按首次买入顺序）触发，税池返还给该买家
contract LuckyBuyerMod is IModule {
    address public token;
    bool public initialized;
    uint256 public target;
    mapping(address => uint256) public orderNo;
    uint256 public joinedCount;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event LuckyBuyer(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        target = n == 0 ? 88 : n;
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
            emit LuckyBuyer(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (orderNo[buyer] == 0) {
            joinedCount += 1;
            orderNo[buyer] = joinedCount;
            if (joinedCount == target) pendingWinner = buyer;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
