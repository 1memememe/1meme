// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 斐波那契金额：买入金额是斐波那契数（≤ 1e6 判定）→ 返税
contract LuckyFibMod is IModule {
    address public token;
    bool public initialized;
    uint256[30] public fibs;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Fibo(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        fibs[0] = 1; fibs[1] = 2;
        for (uint256 i = 2; i < 30; i++) fibs[i] = fibs[i - 1] + fibs[i - 2];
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
            emit Fibo(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        for (uint256 i = 0; i < 30; i++) {
            if (paid == fibs[i]) { pendingWinner = buyer; break; }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
