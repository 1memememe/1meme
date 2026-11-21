// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 闪购彩蛋：X 秒内价格涨超 Y%，触发那笔买家拿走税池
contract FlashSaleMod is IModule {
    address public token;
    bool public initialized;
    uint256 public window;
    uint256 public pctBps;
    uint256 public lastPrice;
    uint256 public lastTime;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Flash(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 w, uint256 pct) = abi.decode(data, (uint256, uint256));
            window = w == 0 ? 60 : w;
            pctBps = pct == 0 ? 1000 : pct;
        } else {
            window = 60;
            pctBps = 1000;
        }
        token = t;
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
            emit Flash(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (lastPrice != 0 && block.timestamp - lastTime <= window && p >= lastPrice + (lastPrice * pctBps) / 10000) {
            pendingWinner = buyer;
        }
        lastPrice = p;
        lastTime = block.timestamp;
    }

    function onSell(address, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (ok && ret.length >= 32) { lastPrice = abi.decode(ret, (uint256)); lastTime = block.timestamp; }
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
