// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 最后两买家：毕业时最后两位不同买家均分税池
contract LastTwoMod is IModule {
    address public token;
    bool public initialized;
    address public last1;
    address public last2;
    uint256 public pot;
    bool public paidOut;

    event Two(address a, address b, uint256 each);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (buyer == last1) return;
        last2 = last1;
        last1 = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 count = (last1 != address(0) ? 1 : 0) + (last2 != address(0) ? 1 : 0);
        if (count == 0) return;
        uint256 each = pot / count;
        pot = 0;
        if (last1 != address(0)) {
            (bool ok1,) = last1.call{value: each}("");
            if (!ok1) pot += each;
        }
        if (last2 != address(0)) {
            (bool ok2,) = last2.call{value: each}("");
            if (!ok2) pot += each;
        }
        emit Two(last1, last2, each);
    }

    receive() external payable {}
}
