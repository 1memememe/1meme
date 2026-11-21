// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运星期：每周指定星期几（0=周日 … 6=周六）买入，税池返还给该买家
contract LuckyWeekdayMod is IModule {
    address public token;
    bool public initialized;
    uint256 public weekday;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Weekday(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 wd = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        weekday = wd > 6 ? 6 : wd;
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
            emit Weekday(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 wd = ((block.timestamp / 1 days) + 4) % 7;
        if (wd == weekday) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
