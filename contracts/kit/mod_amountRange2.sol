// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 双区间彩蛋：买入金额落在区间 A 或区间 B 内 → 返税
contract AmountRange2Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public a1;
    uint256 public a2;
    uint256 public b1;
    uint256 public b2;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Range(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        token = t;
        if (data.length >= 128) {
            (uint256 x1, uint256 x2, uint256 y1, uint256 y2) = abi.decode(data, (uint256, uint256, uint256, uint256));
            a1 = x1; a2 = x2; b1 = y1; b2 = y2;
        } else {
            a1 = 0.01 ether; a2 = 0.05 ether;
            b1 = 0.1 ether; b2 = 0.5 ether;
        }
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 审计：单次最多拿池子 30%，池子不被一次性掏空
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Range(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if ((paid >= a1 && paid <= a2) || (paid >= b1 && paid <= b2)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
