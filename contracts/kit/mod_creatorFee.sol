// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 创作者分成模块：收到的税立即转给创建者
contract CreatorFeeMod is IModule {
    address public token;
    bool public initialized;
    address public creator;
    uint256 public totalPaid;
    uint256 public stuck;      // 创建者拒收的税（待提取），外部捐赠不算

    event Paid(uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        address c = data.length >= 32 ? abi.decode(data, (address)) : address(0);
        require(c != address(0), "zero creator");   // 防税收永久烧毁
        token = t;
        creator = c;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken {
        if (msg.value == 0) return;
        uint256 amt = msg.value;
        (bool ok,) = creator.call{value: amt}("");
        if (ok) { totalPaid += amt; emit Paid(amt); }
        else stuck += amt;   // 失败则记为 stuck，由 creator 提取；外部捐赠不算
    }

    function onBuy(address, uint256, uint256) external override onlyToken {}
    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    function withdraw() external {
        require(msg.sender == creator, "auth");
        uint256 amt = stuck;
        require(amt > 0, "empty");
        stuck = 0;
        (bool ok,) = creator.call{value: amt}("");
        if (!ok) { stuck += amt; revert("pay"); }
    }

    receive() external payable {}
}
