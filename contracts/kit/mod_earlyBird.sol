// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 早期买家模块：前 N 名买家按名次获得税池分红权重（第 1 名权重最大）
contract EarlyBirdMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxMembers;   // 前 N 名
    mapping(address => uint256) public weight;      // 名次权重
    mapping(address => uint256) public claimable;
    uint256 public accPerWeight;                    // 每单位权重累计分红（放大 1e18）
    uint256 public totalWeight;
    uint256 public memberCount;
    uint256 public undistributed;

    event Enrolled(address indexed buyer, uint256 rank);
    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        maxMembers = n == 0 ? 100 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        if (amount == 0) return;
        if (totalWeight == 0) { undistributed += amount; return; }
        amount += undistributed; undistributed = 0;
        accPerWeight += (amount * 1e18) / totalWeight;
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (memberCount >= maxMembers || weight[buyer] > 0) return;
        memberCount += 1;
        uint256 w = maxMembers - memberCount + 1;   // 第 1 名 = N，第 N 名 = 1
        weight[buyer] = w;
        totalWeight += w;
        emit Enrolled(buyer, memberCount);
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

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
