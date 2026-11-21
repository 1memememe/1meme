// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 最大单笔彩蛋：毕业时税池发给单笔买入金额最大的买家
contract MaxBuyMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxPaid;
    address public maxBuyer;
    uint256 public pot;
    bool public paidOut;

    event MaxBuy(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        if (paid > maxPaid) {
            maxPaid = paid;
            maxBuyer = buyer;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || maxBuyer == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = maxBuyer.call{value: amt}("");
        if (!ok) pot = amt;
        emit MaxBuy(maxBuyer, amt);
    }

    receive() external payable {}
}
