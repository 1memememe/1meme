// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 机器人盾：买入间隔 < X 秒视为机器人，毕业时机器人无权分税池
contract BotShieldMod is IModule {
    address public token;
    bool public initialized;
    uint256 public minGap;
    uint256 public lastBuyTime;
    bool public hasLast;
    mapping(address => bool) public isBot;
    mapping(address => uint256) public weight;
    uint256 public totalWeight;      // 非机器人权重
    uint256 public pot;
    bool public graduated;
    mapping(address => uint256) public claimed;

    event Bot(address indexed who);
    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 g = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        minGap = g == 0 ? 3 : g;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        if (hasLast && block.timestamp - lastBuyTime >= minGap && isBot[buyer]) {
            isBot[buyer] = false;   // 审计 #17：慢买一次即可康复，不再永久标记
        }
        if (hasLast && block.timestamp - lastBuyTime < minGap) {
            if (!isBot[buyer]) { isBot[buyer] = true; emit Bot(buyer); }
        }
        lastBuyTime = block.timestamp;
        hasLast = true;
        if (!isBot[buyer]) {
            weight[buyer] += tokensOut;
            totalWeight += tokensOut;
        }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        if (isBot[seller]) return;
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
    }

    function onGraduated(address, uint256) external override onlyToken { graduated = true; }

    function pending(address who) public view returns (uint256) {
        if (!graduated || isBot[who] || weight[who] == 0 || totalWeight == 0) return 0;
        uint256 due = pot * weight[who] / totalWeight;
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
