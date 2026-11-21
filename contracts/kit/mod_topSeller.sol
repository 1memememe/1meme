// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 卖家之王：毕业时卖出总额最多的人拿走税池
contract TopSellerMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public soldOut;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event TopSeller(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address, uint256, uint256) external override onlyToken {}

    function onSell(address seller, uint256, uint256 received) external override onlyToken {
        if (received == 0) return;
        soldOut[seller] += received;
        if (champion == address(0) || soldOut[seller] > soldOut[champion]) champion = seller;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit TopSeller(champion, amt);
    }

    receive() external payable {}
}
