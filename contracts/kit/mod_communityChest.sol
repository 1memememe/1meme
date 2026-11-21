// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 社区金库：毕业时税池全额转给指定的社区钱包（DAO/国库）
contract CommunityChestMod is IModule {
    address public token;
    bool public initialized;
    address public vault;
    uint256 public pot;
    bool public paidOut;

    event Chest(address vault, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        address v = data.length >= 32 ? abi.decode(data, (address)) : address(0);
        require(v != address(0), "vault");
        token = t;
        vault = v;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address, uint256, uint256) external override onlyToken {}
    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = vault.call{value: amt}("");
        if (!ok) pot = amt;
        emit Chest(vault, amt);
    }

    receive() external payable {}
}
