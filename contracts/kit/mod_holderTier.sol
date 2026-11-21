// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 大户席位：毕业时持有 ≥ 总量 1% 的持有人均分税池
contract HolderTierMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public weight;
    uint256 public totalWeight;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Tier(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        weight[buyer] += tokensOut;
        totalWeight += tokensOut;
        if (!joined[buyer] && members.length < 120) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || totalWeight == 0) return;
        paidOut = true;
        uint256 min = totalWeight / 100;
        uint256 count = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (weight[members[i]] >= min) count += 1;
        }
        if (count == 0) return;
        uint256 per = pot / count;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (weight[members[i]] >= min) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Tier(per, count);
    }

    receive() external payable {}
}
