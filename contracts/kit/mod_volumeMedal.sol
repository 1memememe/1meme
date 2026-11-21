// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 交易量勋章：毕业时税池发给交易量第一名（买卖合计金额）
contract VolumeMedalMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public volume;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event Medal(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        volume[who] += amt;
        if (champion == address(0) || volume[who] > volume[champion]) champion = who;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit Medal(champion, amt);
    }

    receive() external payable {}
}
