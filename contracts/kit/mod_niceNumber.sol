// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 顺子金额：买入金额末三位是连续数字（123、234…789 或 987、876…）→ 返税
contract NiceNumberMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Nice(address indexed who, uint256 amount);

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
            emit Nice(w, prize);
        }
    }

    function isStraight(uint256 a, uint256 b, uint256 c) internal pure returns (bool) {
        return (a + 1 == b && b + 1 == c) || (c + 1 == b && b + 1 == a);
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        uint256 x = paid % 1000;
        uint256 c = x % 10;
        uint256 b = (x / 10) % 10;
        uint256 a = x / 100;
        if (isStraight(a, b, c)) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
