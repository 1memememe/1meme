// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 持有打卡模块：连续持有满 N 天后可领取分红。
/// 税池按持仓量权重累计；卖出按量减少权重；持有不足 N 天领不了。
contract StreakMod is IModule {
    address public token;
    bool public initialized;
    uint256 public holdDays;            // 需要连续持有天数
    mapping(address => uint256) public start; // 首次买入时间
    mapping(address => uint256) public weight;
    mapping(address => uint256) public claimed;
    uint256 public accPerWeight;
    uint256 public totalWeight;
    uint256 public undistributed;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        holdDays = d == 0 ? 7 : d;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        if (amount == 0) return;
        if (totalWeight == 0) { undistributed += amount; return; }
        amount += undistributed; undistributed = 0;
        accPerWeight += (amount * 1e18) / totalWeight;
    }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        if (start[buyer] == 0) start[buyer] = block.timestamp;
        _settle(buyer);
        weight[buyer] += tokensOut;
        totalWeight += tokensOut;
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        _settle(seller);
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    function _settle(address who) internal {
        // 结算到 claimed，使后续 due 只算增量
        claimed[who] = (weight[who] * accPerWeight) / 1e18;
    }

    function eligible(address who) public view returns (bool) {
        return start[who] != 0 && block.timestamp >= start[who] + holdDays * 1 days;
    }

    function pending(address who) public view returns (uint256) {
        uint256 due = (weight[who] * accPerWeight) / 1e18;
        uint256 paid = claimed[who];
        return due > paid ? due - paid : 0;
    }

    function claim() external {
        require(eligible(msg.sender), "not yet");
        uint256 amt = pending(msg.sender);
        require(amt > 0, "none");
        claimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
