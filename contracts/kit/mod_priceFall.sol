// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 回踩彩蛋：价格从历史高点回落 ≥10% 但仍高于发行价 → 返税（健康回调）
contract PriceFallMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    uint256 public peak;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Fall(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
        peak = issuePrice;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Fall(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p > peak) peak = p;
        if (p <= peak * 9 / 10 && p > issuePrice) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
