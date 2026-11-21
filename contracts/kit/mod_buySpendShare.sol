// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 按花费分红·实时版：每笔税实时按「买入总花费」比例分红，内盘/毕业后随时领取
contract BuySpendShareMod is IModule {
    address public token;
    bool public initialized;

    uint256 public accPerShare;      // 每 1 wei 花费累计分红 ×1e18
    uint256 public totalSpent;       // 总花费（份额）
    uint256 public carry;            // 无买家时挂账

    mapping(address => uint256) public spent;       // 用户累计花费（份额）
    mapping(address => uint256) public debt;        // 快照
    mapping(address => uint256) public pending;     // 已结算未领取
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
        if (totalSpent == 0) { carry += amt; return; }
        accPerShare += (carry + amt) * 1e18 / totalSpent;
        carry = 0;
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        _accrue(buyer);
        spent[buyer] += paid;
        totalSpent += paid;
        debt[buyer] = spent[buyer] * accPerShare / 1e18;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    function _accrue(address who) internal {
        uint256 s = spent[who];
        uint256 earned = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (earned > owed) pending[who] += earned - owed;
        debt[who] = earned;
    }

    function claimable(address who) public view returns (uint256) {
        uint256 s = spent[who];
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
