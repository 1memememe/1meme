// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 二重彩：金额末位 = N 且区块号末位 = M，双条件同时满足 → 返税
contract DoubleMatchMod is IModule {
    address public token;
    bool public initialized;
    uint256 public n;
    uint256 public m;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Double(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 a, uint256 b) = abi.decode(data, (uint256, uint256));
            n = a > 9 ? 9 : a;
            m = b > 9 ? 9 : b;
        } else {
            n = 7;
            m = 7;
        }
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
            emit Double(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid % 10 == n && block.number % 10 == m) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
