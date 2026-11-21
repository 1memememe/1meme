// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 梭哈彩蛋：单笔买入 ≥ 池子 X% 触发，税池返还给该大户
contract YoloMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pctBps;      // 池子占比（默认 5% = 500 bps）
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Yolo(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 pct = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        pctBps = pct == 0 ? 500 : pct;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 铁律：单次最多发税池 30%
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Yolo(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("realQuote()"));
        if (!ok || ret.length < 32 || paid == 0) return;
        uint256 raised = abi.decode(ret, (uint256));
        if (raised == 0) return;
        if (paid * 10000 / raised >= pctBps) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
