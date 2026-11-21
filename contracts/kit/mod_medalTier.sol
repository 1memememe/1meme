// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 勋章等级：单笔买入 ≥ 银牌线记白银、≥ 金牌线记黄金；毕业时黄金买家均分税池
contract MedalTierMod is IModule {
    address public token;
    bool public initialized;
    uint256 public goldLine;
    uint256 public silverLine;
    mapping(address => bool) public gold;
    mapping(address => bool) public silver;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Medals(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 s, uint256 g) = abi.decode(data, (uint256, uint256));
            silverLine = s == 0 ? 0.1 ether : s;
            goldLine = g == 0 ? 0.5 ether : g;
        } else {
            silverLine = 0.1 ether;
            goldLine = 0.5 ether;
        }
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid >= goldLine) gold[buyer] = true;
        if (paid >= silverLine) silver[buyer] = true;
        if (!joined[buyer] && members.length < 120) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 count = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (gold[members[i]]) count += 1;
        }
        if (count == 0) return;
        uint256 per = pot / count;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            if (gold[members[i]]) {
                (bool ok,) = members[i].call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Medals(per, count);
    }

    receive() external payable {}
}
