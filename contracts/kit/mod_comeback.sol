// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 回归奖励：卖出后间隔 ≥ X 天再次买入，税池返还给回归的买家
contract ComebackMod is IModule {
    address public token;
    bool public initialized;
    uint256 public gapSeconds;
    mapping(address => uint256) public lastSell;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Back(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        gapSeconds = (d == 0 ? 7 : d) * 1 days;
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
            emit Back(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 ls = lastSell[buyer];
        if (ls != 0 && block.timestamp >= ls + gapSeconds) pendingWinner = buyer;
    }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        lastSell[seller] = block.timestamp;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
