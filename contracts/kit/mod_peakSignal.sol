// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 新高里程碑：价格连续创新高 N 次，触发时税池发给那笔的买家
contract PeakSignalMod is IModule {
    address public token;
    bool public initialized;
    uint256 public n;
    uint256 public peak;
    uint256 public newHighs;
    address public pendingWinner;
    uint256 public pot;

    event Peak(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 _n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        n = _n == 0 ? 3 : _n;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        peak = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            emit Peak(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (p > peak) {
            peak = p;
            newHighs += 1;
            if (newHighs >= n) { newHighs = 0; pendingWinner = buyer; }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
