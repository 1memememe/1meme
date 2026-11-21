// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 大玩家：毕业时买入总金额第一名拿走税池
contract BigSpenderMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public spent;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event Big(address indexed who, uint256 amount);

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
        spent[buyer] += paid;
        if (champion == address(0) || spent[buyer] > spent[champion]) champion = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit Big(champion, amt);
    }

    receive() external payable {}
}
