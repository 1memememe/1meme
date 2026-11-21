// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 首位买家：毕业时把税池全部发给第一个买入的人
contract FirstBuyBackMod is IModule {
    address public token;
    bool public initialized;
    address public firstBuyer;
    uint256 public pot;
    bool public paidOut;

    event Paid(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (firstBuyer == address(0)) firstBuyer = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || firstBuyer == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = firstBuyer.call{value: amt}("");
        if (!ok) pot = amt;
        emit Paid(firstBuyer, amt);
    }

    receive() external payable {}
}
