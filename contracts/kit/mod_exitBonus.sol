// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 离场礼：每次卖出把当前税池的 X% 返还给卖家
contract ExitBonusMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pctBps;      // 每次返还比例（默认 10%）
    uint256 public pot;
    uint256 public totalPaid;

    event Exit(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 pct = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        pctBps = pct == 0 ? 1000 : pct;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address, uint256, uint256) external override onlyToken {}

    function onSell(address seller, uint256, uint256) external override onlyToken {
        uint256 bonus = pot * pctBps / 10000;
        if (bonus == 0) return;
        pot -= bonus;
        (bool ok,) = seller.call{value: bonus}("");
        if (!ok) pot += bonus;
        totalPaid += bonus;
        emit Exit(seller, bonus);
    }

    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
