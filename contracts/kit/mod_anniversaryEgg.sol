// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 周年彩蛋：每隔 N 天触发一次，税池随机发给一名真实买家
contract AnniversaryEggMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;       // 天数
    uint256 public lastEgg;
    address[] public players;
    uint256 public pot;
    uint256 public totalEggs;

    event Egg(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = (d == 0 ? 365 : d) * 1 days;
        lastEgg = block.timestamp;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (players.length >= 800) return;   // 审计 C1：防无界数组毕业 OOG
        players.push(buyer);
        if (block.timestamp >= lastEgg + every && players.length > 0 && pot > 0) {
            lastEgg = block.timestamp;
            uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, block.number, players.length))) % players.length;
            address w = players[idx];
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalEggs += 1;
            emit Egg(w, prize);
            delete players;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
