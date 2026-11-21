// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 七彩集齐：连续买入的金额末位集齐 7 个不同数字，第 7 笔买家拿走税池
contract Rainbow7Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public seenBits;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Rainbow(address indexed who, uint256 amount);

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
            emit Rainbow(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        seenBits |= (1 << (paid % 10));
        // 统计不同末位数
        uint256 count = 0;
        for (uint256 i = 0; i < 10; i++) {
            if ((seenBits >> i) & 1 == 1) count += 1;
        }
        if (count >= 7) { pendingWinner = buyer; seenBits = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
