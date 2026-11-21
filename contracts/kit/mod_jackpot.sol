// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 抽奖模块：每 N 次买入开一次奖，随机抽一名买入者
contract JackpotMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public counter;
    uint256 public pot;
    address public lastWinner;
    uint256 public lastPrize;
    address[] public players;

    event Draw(address winner, uint256 prize);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = n == 0 ? 50 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken { pot += amount; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (players.length >= 800) return;   // 审计 C1：防无界数组毕业 OOG
        players.push(buyer);
        counter += 1;
        if (counter >= every && pot > 0) {
            counter = 0;
            // 伪随机：仅用于娱乐，不做安全保证
            uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, block.number, players.length))) % players.length;
            address w = players[idx];
            uint256 prize = pot;
            pot = 0;
            lastWinner = w; lastPrize = prize;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            emit Draw(w, prize);
            delete players;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}
    receive() external payable {}
}
