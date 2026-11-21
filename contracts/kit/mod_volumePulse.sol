// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 量能脉冲：累计买入金额达到 X 时触发，税池发给凑够 X 的那笔买家，然后清零重计
contract VolumePulseMod is IModule {
    address public token;
    bool public initialized;
    uint256 public target;
    uint256 public acc;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Pulse(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 x = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        target = x == 0 ? 1 ether : x;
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
            emit Pulse(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        acc += paid;
        if (acc >= target) { pendingWinner = buyer; acc = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
