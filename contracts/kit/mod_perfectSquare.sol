// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 完全平方数彩蛋：买入金额（wei）是完全平方数 → 返税
contract PerfectSquareMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Square(address indexed who, uint256 amount);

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
            uint256 prize = pot * 30 / 100; pot -= prize;   // 铁律：单次最多发税池 30%
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Square(w, prize);
        }
    }

    function isSquare(uint256 x) public pure returns (bool) {
        if (x == 0) return false;
        // 牛顿法取整平方根再验证
        uint256 r = x;
        while (r * r > x) {
            r = (r + x / r) / 2;
        }
        return r * r == x;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (isSquare(paid)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
