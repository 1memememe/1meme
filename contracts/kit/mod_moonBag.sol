// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 登月包：价格涨到 X 倍时定格——按触发时持仓比例分税池（持有人 claim）
contract MoonBagMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pctBps;      // 涨幅（10000 = 涨一倍）
    uint256 public issuePrice;
    bool public triggered;
    mapping(address => uint256) public weight;
    uint256 public totalWeight;
    uint256 public pot;
    mapping(address => uint256) public claimed;

    event Moon();

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 pct = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        pctBps = pct == 0 ? 10000 : pct;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        weight[buyer] += tokensOut;
        totalWeight += tokensOut;
        if (triggered) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p >= issuePrice + (issuePrice * pctBps) / 10000) { triggered = true; emit Moon(); }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    function pending(address who) public view returns (uint256) {
        if (!triggered || totalWeight == 0 || weight[who] == 0) return 0;
        uint256 due = pot * weight[who] / totalWeight;
        return due > claimed[who] ? due - claimed[who] : 0;
    }

    function claim() external {
        uint256 amt = pending(msg.sender);
        require(amt > 0, "none");
        claimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
    }

    receive() external payable {}
}
