// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 波段王：毕业时净已实现收益（卖得-买花）最多的人拿走税池
contract RoundTripperMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public realized;
    address public champion;
    uint256 public pot;
    bool public paidOut;

    event Tripper(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        realized[buyer] = paid > realized[buyer] ? 0 : realized[buyer] - paid;
        _upd(buyer);
    }

    function onSell(address seller, uint256, uint256 received) external override onlyToken {
        realized[seller] += received;
        _upd(seller);
    }

    function _upd(address who) internal {
        if (champion == address(0) || realized[who] > realized[champion]) champion = who;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || champion == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = champion.call{value: amt}("");
        if (!ok) pot = amt;
        emit Tripper(champion, amt);
    }

    receive() external payable {}
}
