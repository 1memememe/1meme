// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 模块：交易排行榜（记录每个地址的买入次数与总额）
contract HolderRankMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public buys;
    mapping(address => uint256) public volume;
    address[] public top;
    uint256 public totalEvents;

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken {}
    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (buys[buyer] == 0) top.push(buyer);
        buys[buyer] += 1;
        totalEvents += 1;
    }
    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}
    function topCount() external view returns (uint256) { return top.length; }
}
