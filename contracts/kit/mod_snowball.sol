// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 雪球彩蛋：连续 N 笔买入金额一笔比一笔大，第 N 笔买家拿走税池
contract SnowballMod is IModule {
    address public token;
    bool public initialized;
    uint256 public need;
    uint256 public lastPaid;
    uint256 public streak;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Snowball(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        need = n == 0 ? 4 : n;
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
            emit Snowball(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid > lastPaid) { streak += 1; } else { streak = 1; }
        lastPaid = paid;
        if (streak >= need) { pendingWinner = buyer; streak = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
