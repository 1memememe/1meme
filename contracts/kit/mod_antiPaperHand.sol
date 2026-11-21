// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 纸手惩罚·实时版：卖过的人立即停止分红（份额清零，已赚保留），只分给从未卖出的买家；内盘/毕业后随时领取
contract AntiPaperHandMod is IModule {
    address public token;
    bool public initialized;

    uint256 public accPerShare;      // 每 1 wei 忠诚买入累计分红 ×1e18
    uint256 public totalLoyal;
    uint256 public carry;

    mapping(address => uint256) public weight;      // 累计买入量
    mapping(address => uint256) public share;       // 有效份额（卖出后=0）
    mapping(address => bool) public sold;
    mapping(address => uint256) public debt;
    mapping(address => uint256) public pending;
    mapping(address => uint256) public totalClaimed;

    event Claimed(address indexed who, uint256 amount);
    event PaperHand(address indexed who);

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
        if (totalLoyal == 0) { carry += amt; return; }
        accPerShare += (carry + amt) * 1e18 / totalLoyal;
        carry = 0;
    }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        _accrue(buyer);
        weight[buyer] += tokensOut;
        if (!sold[buyer]) {
            share[buyer] += tokensOut;
            totalLoyal += tokensOut;
        }
        debt[buyer] = share[buyer] * accPerShare / 1e18;
    }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        if (!sold[seller]) {
            _accrue(seller);
            sold[seller] = true;
            totalLoyal -= share[seller];
            share[seller] = 0;
            debt[seller] = 0;
            emit PaperHand(seller);
        }
    }

    function onGraduated(address, uint256) external override onlyToken {}

    function _accrue(address who) internal {
        uint256 s = share[who];
        uint256 earned = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (earned > owed) pending[who] += earned - owed;
        debt[who] = earned;
    }

    function claimable(address who) public view returns (uint256) {
        uint256 s = share[who];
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
