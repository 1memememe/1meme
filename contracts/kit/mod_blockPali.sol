// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 区块回文：当前区块号是回文数（如 12321）→ 返税
contract BlockPaliMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Pali(address indexed who, uint256 amount);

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
            emit Pali(w, prize);
        }
    }

    function isPalin(uint256 x) public pure returns (bool) {
        if (x < 10) return false;
        uint256 rev = 0;
        uint256 n = x;
        while (n > 0) { rev = rev * 10 + n % 10; n /= 10; }
        return rev == x;
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (isPalin(block.number)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
