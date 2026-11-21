// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 时间加权分红：持有时间越长权重越高（weight × 持有秒数），毕业按加权比例分税池
contract DiamondWeightMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public weight;
    mapping(address => uint256) public firstSet;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public graduated;
    mapping(address => uint256) public share;       // 毕业定格后的加权份额
    uint256 public totalShare;
    mapping(address => uint256) public claimed;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        if (firstSet[buyer] == 0) firstSet[buyer] = block.timestamp;
        weight[buyer] += tokensOut;
        if (!joined[buyer] && members.length < 120) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        weight[seller] = tokensIn > w ? 0 : w - tokensIn;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (graduated) return;
        graduated = true;
        uint256 total = 0;
        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            if (weight[m] == 0 || firstSet[m] == 0) continue;
            uint256 w = weight[m] * (block.timestamp - firstSet[m] + 1);
            share[m] = w;
            total += w;
        }
        totalShare = total;
    }

    function pending(address who) public view returns (uint256) {
        if (!graduated || totalShare == 0 || share[who] == 0) return 0;
        uint256 due = pot * share[who] / totalShare;
        return due > claimed[who] ? due - claimed[who] : 0;
    }

    function claim() external {
        uint256 amt = pending(msg.sender);
        require(amt > 0, "none");
        claimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
