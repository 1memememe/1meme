// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 耳语彩蛋：毕业时税池发给交易额最小（但 ≥1 笔）的买家，奖励安静的参与者
contract WhisperMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public volume;
    address public quietest;
    uint256 public pot;
    bool public paidOut;

    event Whisper(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        volume[who] += amt;
        if (quietest == address(0) || volume[who] < volume[quietest]) quietest = who;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || quietest == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = quietest.call{value: amt}("");
        if (!ok) pot = amt;
        emit Whisper(quietest, amt);
    }

    receive() external payable {}
}
