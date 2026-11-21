// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 黄金比例彩蛋：价格处于发行价 1.618 倍的 ±1% 区间内买入 → 返税
contract GoldenRatioMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Golden(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        issuePrice = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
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
            emit Golden(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32 || issuePrice == 0) return;
        uint256 p = abi.decode(ret, (uint256));
        uint256 target = issuePrice * 1618 / 1000;   // 1.618 倍
        uint256 band = target / 100;                 // ±1%
        if (p >= target - band && p <= target + band) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
