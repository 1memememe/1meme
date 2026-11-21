// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 净买入之王：毕业时净买入（买入-卖出）最多的人拿走税池
contract TopNetBuyerMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public net;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event King(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        net[buyer] += tokensOut;
        _upd(buyer);
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        net[seller] = tokensIn > net[seller] ? 0 : net[seller] - tokensIn;
        _upd(seller);
    }

    function _upd(address who) internal {
        if (champion == address(0) || net[who] > net[champion]) champion = who;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit King(champion, amt);
    }

    receive() external payable {}
}
