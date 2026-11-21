// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 毕业彩蛋：毕业时税池随机发给一名真实买家
contract GraduationEggMod is IModule {
    address public token;
    bool public initialized;
    address[] public players;
    uint256 public pot;
    address public winner;
    uint256 public prize;

    event Egg(address indexed winner, uint256 prize);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken { if (players.length < 800) players.push(buyer); }   // 审计 C1 上限

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (players.length == 0) return;
        // 伪随机（娱乐用途）
        uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, block.number, players.length))) % players.length;
        winner = players[idx];
        prize = pot; pot = 0;
        (bool ok,) = winner.call{value: prize}("");
        if (!ok) pot = prize;
        emit Egg(winner, prize);
    }

    receive() external payable {}
}
