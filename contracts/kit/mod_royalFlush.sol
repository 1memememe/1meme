// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 皇家顺子：连续 5 笔买入金额末位是 9,0,1,2,3（跨零顺子），第 5 笔买家拿税池
contract RoyalFlushMod is IModule {
    address public token;
    bool public initialized;
    uint256 public lastTail;
    uint256 public streak;
    bool public hasLast;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Royal(address indexed who, uint256 amount);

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
            emit Royal(w, prize);
        }
    }

    function nextOf(uint256 t) internal pure returns (uint256) {
        return (t + 1) % 10;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        uint256 tail = paid % 10;
        if (hasLast && tail == nextOf(lastTail)) { streak += 1; } else { streak = 1; }
        lastTail = tail;
        hasLast = true;
        if (streak >= 5) { pendingWinner = buyer; streak = 0; hasLast = false; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
