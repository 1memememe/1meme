// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运区块模块：每 N 个区块一次开奖。
/// 中奖的那笔买入，把奖池（累计的税）全部退给买家；未中奖的税继续累积。
contract LuckyBlockMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;      // 区块间隔（block.number % every == 0 时中奖）
    uint256 public pot;
    address public lastBuyer;
    bool public lastWin;
    uint256 public totalWins;

    event Refunded(address indexed buyer, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = n == 0 ? 100 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (lastWin && lastBuyer != address(0)) {
            uint256 prize = pot;
            pot = 0;
            lastWin = false;
            (bool ok,) = lastBuyer.call{value: prize}("");
            if (ok) { totalWins += 1; emit Refunded(lastBuyer, prize); }
            else pot = prize;
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        lastBuyer = buyer;
        lastWin = (block.number % every == 0);
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}
    receive() external payable {}
}
