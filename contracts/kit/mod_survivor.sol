// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸存者：毕业时仍持有 ≥ 初始买入量一半的人，均分税池
contract SurvivorMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public bought;
    mapping(address => uint256) public held;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Survivor(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        bought[buyer] += tokensOut;
        held[buyer] += tokensOut;
        _join(buyer);
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        held[seller] = tokensIn > held[seller] ? 0 : held[seller] - tokensIn;
        _join(seller);
    }

    function _join(address who) internal {
        if (!joined[who] && members.length < 120) { joined[who] = true; members.push(who); }
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 count = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (held[members[i]] >= bought[members[i]] / 2) count += 1;
        }
        if (count == 0) return;
        uint256 per = pot / count;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (held[members[i]] >= bought[members[i]] / 2) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Survivor(per, count);
    }

    receive() external payable {}
}
