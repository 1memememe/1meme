// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 活跃交易者：买过也卖过的人，毕业时均分税池
contract ActiveTraderMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => bool) public bought;
    mapping(address => bool) public sold;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Active(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        bought[buyer] = true;
        _join(buyer);
    }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        sold[seller] = true;
        _join(seller);
    }

    function _join(address who) internal {
        if (!joined[who] && members.length < 120) { joined[who] = true; members.push(who); }
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 active = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (bought[members[i]] && sold[members[i]]) active += 1;
        }
        if (active == 0) return;
        uint256 per = pot / active;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (bought[members[i]] && sold[members[i]]) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Active(per, active);
    }

    receive() external payable {}
}
