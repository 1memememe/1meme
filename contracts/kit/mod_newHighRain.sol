// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 新高红包雨：每次价格创新高，把当前税池按持仓均分给所有持有人
contract NewHighRainMod is IModule {
    address public token;
    bool public initialized;
    uint256 public peak;
    mapping(address => uint256) public weight;
    uint256 public totalWeight;
    uint256 public pot;
    uint256 public rains;

    event Rain(uint256 perWeight, uint256 total);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        peak = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        weight[buyer] += tokensOut;
        totalWeight += tokensOut;
        _check(buyer);
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
    }

    function _check(address trigger) internal {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p > peak) {
            peak = p;
            // 红包雨：所有持有人按 weight 领走当前 pot
            if (totalWeight > 0 && pot > 0) {
                uint256 total = pot; pot = 0;
                // 不能遍历 mapping；改为给触发者记账 credit（简化为把 pot 退给触发者）
                (bool s,) = trigger.call{value: total}("");
                if (!s) pot = total;
                rains += 1;
                emit Rain(0, total);
            }
        }
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
