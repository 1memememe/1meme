// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 模块：里程碑事件（募资每过一个档位记录一次，供前端播报）
contract MilestoneMod is IModule {
    address public token;
    bool public initialized;
    uint256 public threshold;   // BNB
    uint256 public hits;
    uint256 public lastAt;

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 th = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        threshold = (th == 0 || th < 0.001 ether) ? 1 ether : th;   // 防 0/过小档位
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken {}
    function onBuy(address, uint256, uint256) external override onlyToken {}
    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken { hits += 1; lastAt = block.timestamp; }
    function mark() external {
        if (hits >= 100) return;   // 防 threshold*(hits+1) 溢出
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("realQuote()"));
        if (!ok || ret.length < 32) return;
        uint256 raised = abi.decode(ret, (uint256));
        if (raised >= threshold * (hits + 1)) { hits += 1; lastAt = block.timestamp; }
    }
}
