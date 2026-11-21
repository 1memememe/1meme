// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 月相四段：新月/上弦/满月/下弦各占 29.5 天的 1/4，命中设定段（0-3）买入 → 返税
contract MoonPhase4Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public phaseNo;      // 0 新月 1 上弦 2 满月 3 下弦
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event MoonPhase(uint256 phase, address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        phaseNo = n > 3 ? 3 : n;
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
            emit MoonPhase(phaseNo, w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 base = 1672963200;   // 2023-01-06 满月基准
        uint256 cycle = 29.5 days;
        uint256 phase = (block.timestamp - base) % cycle;
        uint256 seg = phase / (cycle / 4);
        if (seg == phaseNo) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
