// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 超级大乐透：毕业时从所有真实买家中随机抽 5 位，均分税池（各 20%）
contract LotterySuperMod is IModule {
    address public token;
    bool public initialized;
    address[] public players;
    uint256 public pot;
    bool public paidOut;
    address[5] public winners;

    event Super5(address[5] winners, uint256 each);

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
        if (paidOut || players.length == 0) return;
        paidOut = true;
        uint256 n = players.length;
        for (uint256 k = 0; k < 5; k++) {
            uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, k, n))) % n;
            winners[k] = players[idx];
            if (k > 0 && winners[k] == winners[k - 1]) winners[k] = players[(idx + 1) % n];
        }
        uint256 each = pot / 5;
        pot = 0;
        for (uint256 k = 0; k < 5; k++) {
            (bool ok,) = winners[k].call{value: each}("");
            if (!ok) pot += each;
        }
        emit Super5(winners, each);
    }

    receive() external payable {}
}
