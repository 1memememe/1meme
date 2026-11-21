// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 持币门票：持有 ≥ X 个代币的买家，毕业时均分税池
contract StakingTicketMod is IModule {
    address public token;
    bool public initialized;
    uint256 public minTokens;
    mapping(address => uint256) public weight;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Ticket(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 min = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        minTokens = min == 0 ? 1000e18 : min;   // 默认 1000 个
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        weight[buyer] += tokensOut;
        if (!joined[buyer] && members.length < 120) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        weight[seller] = tokensIn > w ? 0 : w - tokensIn;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 holders = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (weight[members[i]] >= minTokens) holders += 1;
        }
        if (holders == 0) return;
        uint256 per = pot / holders;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (weight[members[i]] >= minTokens) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Ticket(per, holders);
    }

    receive() external payable {}
}
