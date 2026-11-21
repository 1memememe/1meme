// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 慈善配捐：毕业时税池 50% 给慈善地址、50% 给最后一位买家
contract CharityMatchMod is IModule {
    address public token;
    bool public initialized;
    address public charity;
    address public lastBuyer;
    uint256 public pot;
    bool public paidOut;

    event Match(address charityGot, address buyerGot, uint256 each);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        address c = data.length >= 32 ? abi.decode(data, (address)) : address(0);
        require(c != address(0), "charity");
        token = t;
        charity = c;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken { lastBuyer = buyer; }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || lastBuyer == address(0)) return;
        paidOut = true;
        uint256 half = pot / 2;
        uint256 rest = pot - half;
        pot = 0;
        (bool ok1,) = charity.call{value: half}("");
        (bool ok2,) = lastBuyer.call{value: rest}("");
        if (!ok1) pot += half;
        if (!ok2) pot += rest;
        emit Match(charity, lastBuyer, half);
    }

    receive() external payable {}
}
