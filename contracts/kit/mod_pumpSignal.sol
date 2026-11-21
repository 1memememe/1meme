// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 拉升信号：单笔买入使价格较上一笔涨 ≥ X%，税池发给该买家
contract PumpSignalMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pctBps;
    uint256 public lastPrice;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Pump(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 pct = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        pctBps = pct == 0 ? 1000 : pct;   // 默认 10%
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
            emit Pump(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (lastPrice != 0 && p >= lastPrice + (lastPrice * pctBps) / 10000) pendingWinner = buyer;
        lastPrice = p;
    }

    function onSell(address, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (ok && ret.length >= 32) lastPrice = abi.decode(ret, (uint256));
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
