// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 回文彩蛋：买入金额（wei 十进制）是回文数 → 返税
contract PalinDromeMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Palin(address indexed who, uint256 amount);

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
            emit Palin(w, prize);
        }
    }

    function isPalin(uint256 x) public pure returns (bool) {
        if (x < 10) return false;
        uint256 rev = 0;
        uint256 n = x;
        while (n > 0) { rev = rev * 10 + n % 10; n /= 10; }
        return rev == x;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (isPalin(paid)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
