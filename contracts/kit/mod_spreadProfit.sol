// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 波段利润分红：毕业时已实现收益为正的人均分税池
contract SpreadProfitMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public realized;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Profit(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        realized[buyer] = paid > realized[buyer] ? 0 : realized[buyer] - paid;
        _join(buyer);
    }

    function onSell(address seller, uint256, uint256 received) external override onlyToken {
        realized[seller] += received;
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
            if (realized[members[i]] > 0) count += 1;
        }
        if (count == 0) return;
        uint256 per = pot / count;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (realized[members[i]] > 0) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Profit(per, count);
    }

    receive() external payable {}
}
