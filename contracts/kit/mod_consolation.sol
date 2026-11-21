// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 安慰奖：毕业时随机抽一位"卖过的人"，给他 10% 税池（余下 90% 留在池子里）
contract ConsolationMod is IModule {
    address public token;
    bool public initialized;
    address[] public sellers;
    uint256 public pot;
    bool public paidOut;
    address public winner;

    event Console(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address, uint256, uint256) external override onlyToken {}

    function onSell(address seller, uint256, uint256) external override onlyToken {
        sellers.push(seller);
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || sellers.length == 0) return;
        paidOut = true;
        uint256 idx = uint256(keccak256(abi.encodePacked(block.prevrandao, block.number, sellers.length))) % sellers.length;
        winner = sellers[idx];
        uint256 prize = pot / 10;
        pot -= prize;
        (bool ok,) = winner.call{value: prize}("");
        if (!ok) pot += prize;
        emit Console(winner, prize);
    }

    receive() external payable {}
}
