// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 斐波那契区块：区块号后两位是斐波那契数（1,2,3,5,8,13,21,34,55,89）→ 返税
contract FiboBlockMod is IModule {
    address public token;
    bool public initialized;
    uint256[10] public fibs;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Fibo(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        fibs = [uint256(1), 2, 3, 5, 8, 13, 21, 34, 55, 89];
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
            emit Fibo(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 tail = block.number % 100;
        for (uint256 i = 0; i < 10; i++) {
            if (tail == fibs[i]) { pendingWinner = buyer; break; }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
