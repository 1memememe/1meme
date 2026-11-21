// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 价格里程碑模块：价格涨到目标倍数时触发彩蛋，
/// 把奖池（累计税）发给触发那一笔的买家。只触发一次。
contract PriceLadderMod is IModule {
    address public token;
    bool public initialized;
    uint256 public threshold;    // 触发价格（wei/枚）
    uint256 public pot;
    address public pendingWinner;
    bool public triggered;
    bool public paidOut;

    event Triggered(address indexed winner, uint256 prize);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        require(t != address(0), "token");
        token = t;
        uint256 pctBps = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        uint256 p0 = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 6250000000;
        uint256 pct = pctBps > 10000 ? 10000 : pctBps;   // 10000 = 涨一倍
        threshold = p0 + (p0 * pct) / 10000;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0) && !paidOut) {
            paidOut = true;
            uint256 prize = pot;
            pot = 0;
            (bool ok,) = pendingWinner.call{value: prize}("");
            if (!ok) pot = prize;
            emit Triggered(pendingWinner, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (triggered) return;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p >= threshold) {
            triggered = true;
            pendingWinner = buyer;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}
    receive() external payable {}
}
