// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 挤压彩蛋：连续 5 笔买入价格在 ±1% 内窄幅波动（横盘挤压），第 5 笔买家拿税池
contract PriceSqueezeMod is IModule {
    address public token;
    bool public initialized;
    uint256 public lastPrice;
    uint256 public streak;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Squeeze(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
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
            emit Squeeze(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (!hasLast) { streak = 1; }
        else {
            uint256 band = lastPrice / 100;
            if (p >= lastPrice - band && p <= lastPrice + band) { streak += 1; }
            else { streak = 1; }
        }
        lastPrice = p;
        hasLast = true;
        if (streak >= 5) { pendingWinner = buyer; streak = 0; hasLast = false; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
