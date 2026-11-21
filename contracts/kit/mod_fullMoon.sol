// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 满月彩蛋：29.5 天周期内处于"满月日"（相位前 5%）时买入，税池返还
contract FullMoonMod is IModule {
    address public token;
    bool public initialized;
    uint256 public constant CYCLE = 29.5 days;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Moon(address indexed who, uint256 amount);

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
            emit Moon(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        // 以 2023-01-06（满月）为基准；相位 = 距基准的时间 % 29.5 天
        uint256 base = 1672963200;   // 2023-01-06T00:00Z
        uint256 phase = (block.timestamp - base) % CYCLE;
        // 满月窗口：相位 < 周期 5%（约 1.5 天）
        if (phase < CYCLE / 20) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
