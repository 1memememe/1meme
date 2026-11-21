// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 葫芦：同一买家买入 ≥3 次且卖出 ≥2 次（葫芦牌型），毕业时拿走税池
contract FullHouseMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public buys;
    mapping(address => uint256) public sells;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event FullHouse(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        buys[buyer] += 1;
        _upd(buyer);
    }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        sells[seller] += 1;
        _upd(seller);
    }

    function _upd(address who) internal {
        if (buys[who] >= 3 && sells[who] >= 2) champion = who;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit FullHouse(champion, amt);
    }

    receive() external payable {}
}
