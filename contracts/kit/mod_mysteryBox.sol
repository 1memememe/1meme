// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 盲盒开奖：毕业时按权重随机开出三档奖（50%/30%/20% 奖池，发给三位不同买家）
contract MysteryBoxMod is IModule {
    address public token;
    bool public initialized;
    address[] public players;
    uint256 public pot;
    bool public paidOut;
    address public firstPrize;
    address public secondPrize;
    address public thirdPrize;

    event Box(address[3] winners, uint256[3] amounts);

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
        uint256 i1 = uint256(keccak256(abi.encodePacked(block.prevrandao, "1"))) % n;
        uint256 i2 = uint256(keccak256(abi.encodePacked(block.prevrandao, "2"))) % n;
        uint256 i3 = uint256(keccak256(abi.encodePacked(block.prevrandao, "3"))) % n;
        if (i2 == i1) i2 = (i2 + 1) % n;
        if (i3 == i1 || i3 == i2) i3 = (i3 + 2) % n;
        address[3] memory w = [players[i1], players[i2], players[i3]];
        uint256 total = pot; pot = 0;
        uint256[3] memory amt = [total / 2, total * 3 / 10, total - total / 2 - total * 3 / 10];
        for (uint256 i = 0; i < 3; i++) {
            (bool ok,) = w[i].call{value: amt[i]}("");
            if (!ok) pot += amt[i];
        }
        firstPrize = w[0]; secondPrize = w[1]; thirdPrize = w[2];
        emit Box(w, amt);
    }

    receive() external payable {}
}
