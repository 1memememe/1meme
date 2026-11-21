// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 质数彩蛋：买入笔数是质数（2,3,5,7,11,…）→ 返税（笔数 ≤1000 内判定）
contract PrimeBuyMod is IModule {
    address public token;
    bool public initialized;
    uint256 public counter;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Prime(uint256 n, address indexed who, uint256 amount);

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
            emit Prime(0, w, prize);
        }
    }

    function isPrime(uint256 n) public pure returns (bool) {
        if (n < 2) return false;
        for (uint256 i = 2; i * i <= n; i++) {
            if (n % i == 0) return false;
        }
        return true;
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        counter += 1;
        if (isPrime(counter)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
