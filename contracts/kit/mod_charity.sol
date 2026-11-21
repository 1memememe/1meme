// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 慈善模块：把分到的税自动捐给创建者指定的慈善地址
/// 地址拒收时退回给代币创建者（钱不锁死）
contract CharityMod is IModule {
    address public token;
    bool public initialized;
    address public charity;
    uint256 public stuck;      // 慈善地址拒收的税（待重试），外部捐赠不算

    event Donated(address indexed charity, uint256 amount);
    event FallbackToCreator(uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        address c = data.length >= 32 ? abi.decode(data, (address)) : address(0);
        require(c != address(0), "charity");
        token = t;
        charity = c;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        if (amount == 0) return;
        (bool ok,) = charity.call{value: amount}("");
        if (ok) { emit Donated(charity, amount); return; }
        // 慈善地址拒收（如合约没有 receive）→ 退回给创建者，钱不锁死
        address creator;
        (bool rok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("creator()"));
        if (rok && ret.length >= 32) creator = abi.decode(ret, (address));
        if (creator != address(0)) {
            (bool ok2,) = creator.call{value: amount}("");
            if (ok2) { emit FallbackToCreator(amount); return; }
        }
        // 都失败则留在模块里（记为 stuck，只含税收；外部捐赠永不发）
        stuck += amount;
        emit FallbackToCreator(amount);
    }

    function retry() external {
        uint256 amt = stuck;
        if (amt == 0) return;
        stuck = 0;
        (bool ok,) = charity.call{value: amt}("");
        if (!ok) stuck += amt;
        else emit Donated(charity, amt);
    }

    function onBuy(address, uint256, uint256) external override onlyToken {}
    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}
    receive() external payable {}
}
