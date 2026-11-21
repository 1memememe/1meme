// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 十六进制 A9：买入金额的十六进制表示含字母 A 或数字 9 → 返税
contract HexA9Mod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event HexA9(address indexed who, uint256 amount);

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
            emit HexA9(w, prize);
        }
    }

    function hasA9(uint256 x) public pure returns (bool) {
        while (x > 0) {
            uint256 nib = x & 0xF;
            if (nib == 10 || nib == 9) return true;
            x >>= 4;
        }
        return false;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid != 0 && hasA9(paid)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
