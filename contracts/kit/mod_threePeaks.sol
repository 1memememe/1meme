// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 三峰彩蛋：价格每突破发行价的 2 倍、3 倍、4 倍，各触发一次，税池给突破者
contract ThreePeaksMod is IModule {
    address public token;
    bool public initialized;
    uint256 public issuePrice;
    uint256 public peakLevel;   // 已触发的最大倍数档（0=无）
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Peak(uint256 level, address indexed who, uint256 amount);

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
            emit Peak(peakLevel, w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (issuePrice == 0) return;
        uint256 lv = p / issuePrice;   // 当前倍数
        if (lv > peakLevel && lv >= 2 && lv <= 4) { peakLevel = lv; pendingWinner = buyer; }
        if (lv > peakLevel && lv > 4) peakLevel = 4;   // 超过 4 倍只记到 4
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
