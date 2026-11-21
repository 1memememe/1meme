// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 区块和彩蛋：区块号各位数字之和等于设定值 N → 返税
contract BlockSumMod is IModule {
    address public token;
    bool public initialized;
    uint256 public target;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Sum(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        target = n == 0 ? 7 : n;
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
            emit Sum(w, prize);
        }
    }

    function digitSum(uint256 x) public pure returns (uint256) {
        uint256 s = 0;
        while (x > 0) { s += x % 10; x /= 10; }
        return s;
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (digitSum(block.number) == target) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
