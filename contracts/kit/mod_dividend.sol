// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 分红模块：自己记账持仓权重，收到税后按权重分配，用户来领
/// 只依赖钩子通知，不碰内核状态
contract DividendMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public weight;   // 持仓权重（用买入量近似）
    mapping(address => uint256) public claimable;
    uint256 public accPerWeight;                 // 每单位权重累计分红（放大 1e18）
    uint256 public totalWeight;
    uint256 public totalDistributed;
    uint256 public undistributed;   // 没有持仓者时暂存，下次一起分

    event Distributed(uint256 amount);
    event Claimed(address who, uint256 amount);

    /// 由 ModProxy 构造时 delegatecall 一次：绑定代币地址（无其他参数）
    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        if (amount == 0) return;
        if (totalWeight == 0) { undistributed += amount; return; }   // 暂存
        amount += undistributed;                                     // 把上次暂存的一起分
        undistributed = 0;
        accPerWeight += (amount * 1e18) / totalWeight;
        totalDistributed += amount;
        emit Distributed(amount);
    }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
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
        uint256 w = weight[who];
        if (w == 0) return;
        uint256 due = (w * accPerWeight) / 1e18;
        uint256 paid = claimable[who];
        if (due > paid) claimable[who] = due;
        paid;
    }

    function pending(address who) public view returns (uint256) {
        uint256 due = (weight[who] * accPerWeight) / 1e18;
        uint256 paid = claimable[who];
        return due > paid ? due - paid : 0;
    }

    function claim() external {
        uint256 amt = pending(msg.sender);
        require(amt > 0, "none");
        claimable[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
