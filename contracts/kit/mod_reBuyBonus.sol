// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 复购奖励：同一买家第 N 次买入时，税池返还给该买家
contract ReBuyBonusMod is IModule {
    address public token;
    bool public initialized;
    uint256 public need;
    mapping(address => uint256) public buys;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event ReBuy(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        need = n == 0 ? 2 : n;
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
            emit ReBuy(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        buys[buyer] += 1;
        if (buys[buyer] >= need) { pendingWinner = buyer; buys[buyer] = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
