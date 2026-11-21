// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 鲸鱼警报：单笔买入 ≥ X BNB 触发，税池返还给该大户
contract WhaleAlertMod is IModule {
    address public token;
    bool public initialized;
    uint256 public threshold;   // wei
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Whale(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 th = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        threshold = th == 0 ? 1 ether : th;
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
            emit Whale(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid >= threshold) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
