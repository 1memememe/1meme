// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 首尾呼应：毕业时税池 50% 给第一个买家、50% 给最后买家
contract FirstAndLastMod is IModule {
    address public token;
    bool public initialized;
    address public firstBuyer;
    address public lastBuyer;
    uint256 public pot;
    bool public paidOut;

    event FirstLast(address first, address last, uint256 each);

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
        lastBuyer = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || firstBuyer == address(0)) return;
        paidOut = true;
        uint256 half = pot / 2;
        uint256 rest = pot - half;
        pot = 0;
        if (firstBuyer == lastBuyer) {
            (bool ok0,) = firstBuyer.call{value: half + rest}("");
            if (!ok0) pot = half + rest;
        } else {
            (bool ok1,) = firstBuyer.call{value: half}("");
            (bool ok2,) = lastBuyer.call{value: rest}("");
            if (!ok1) pot += half;
            if (!ok2) pot += rest;
        }
        emit FirstLast(firstBuyer, lastBuyer, half);
    }

    receive() external payable {}
}
