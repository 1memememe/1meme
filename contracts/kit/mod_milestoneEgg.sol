// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 募资里程碑彩蛋：募资每跨过一个档位，税池发给跨档那笔的买家
contract MilestoneEggMod is IModule {
    address public token;
    bool public initialized;
    uint256 public step;        // 档位（wei），默认 1 BNB
    uint256 public level;
    address public pendingWinner;
    uint256 public pot;

    event Egg(address indexed who, uint256 amount);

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
            emit Egg(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("realQuote()"));
        if (!ok || ret.length < 32) return;
        uint256 raised = abi.decode(ret, (uint256));
        uint256 lv = raised / step;
        if (lv > level) { level = lv; pendingWinner = buyer; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
