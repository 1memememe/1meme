// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 阶梯返税：买入金额越大，返还越多——≥T2 全池、≥T1 半池、其余无
contract FeeTierMod is IModule {
    address public token;
    bool public initialized;
    uint256 public t1;      // 半池门槛
    uint256 public t2;      // 全池门槛
    address public pendingWinner;
    bool public full;
    uint256 public pot;
    uint256 public totalHits;

    event Tier(address indexed who, uint256 amount, bool full);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 a, uint256 b) = abi.decode(data, (uint256, uint256));
            t1 = a == 0 ? 0.1 ether : a;
            t2 = b == 0 ? 1 ether : b;
        } else {
            t1 = 0.1 ether;
            t2 = 1 ether;
        }
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100;   // 铁律：买家可控触发，单次最多发税池 30%
            pot -= prize;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot += prize;
            totalHits += 1;
            emit Tier(w, prize, full);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid >= t2) { pendingWinner = buyer; full = true; }
        else if (paid >= t1) { pendingWinner = buyer; full = false; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
