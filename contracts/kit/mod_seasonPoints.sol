// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 积分赛季·实时版：每笔税实时按「累计积分」比例分红，内盘/毕业后随时领取
contract SeasonPointsMod is IModule {
    address public token;
    bool public initialized;

    uint256 public accPerShare;      // 每 1 积分累计分红 ×1e18
    uint256 public totalPoints;
    uint256 public carry;

    mapping(address => uint256) public points;
    mapping(address => uint256) public debt;
    mapping(address => uint256) public pending;
    mapping(address => uint256) public totalClaimed;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken {
        uint256 amt = msg.value;
        if (amt == 0) return;
        if (totalPoints == 0) { carry += amt; return; }
        accPerShare += (carry + amt) * 1e18 / totalPoints;
        carry = 0;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        _accrue(who);
        points[who] += amt;
        totalPoints += amt;
        debt[who] = points[who] * accPerShare / 1e18;
    }

    function onGraduated(address, uint256) external override onlyToken {}

    function _accrue(address who) internal {
        uint256 s = points[who];
        uint256 earned = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (earned > owed) pending[who] += earned - owed;
        debt[who] = earned;
    }

    function claimable(address who) public view returns (uint256) {
        uint256 s = points[who];
        uint256 base = pending[who];
        uint256 extra = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (extra > owed) base += extra - owed;
        return base;
    }

    function claim() external {
        _accrue(msg.sender);
        uint256 amt = pending[msg.sender];
        require(amt > 0, "none");
        pending[msg.sender] = 0;
        totalClaimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
