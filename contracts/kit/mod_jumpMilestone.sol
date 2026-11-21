// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 跳档彩蛋：单笔买入让募资一次跨过 ≥ 2 个档位，税池发给该买家
contract JumpMilestoneMod is IModule {
    address public token;
    bool public initialized;
    uint256 public step;
    uint256 public level;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Jump(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 s = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        step = s == 0 ? 1 ether : s;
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
            emit Jump(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("realQuote()"));
        if (!ok || ret.length < 32) return;
        uint256 lv = abi.decode(ret, (uint256)) / step;
        if (lv >= level + 2) pendingWinner = buyer;
        level = lv;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
