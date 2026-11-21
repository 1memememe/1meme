// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 持仓分红·实时版（蝴蝶 accPerShare 同款）：
/// 每笔税实时记入累计分红；内盘/毕业后持有人随时领取；只对「持有期间」的分红有份
/// 池子/合约/黑洞/模块本身不计份额；可选最低有效持仓（防粉尘）
contract HolderShareMod is IModule {
    address public token;
    bool public initialized;
    uint256 public minShare;

    uint256 public accPerShare;      // 每份额累计分红 ×1e18
    uint256 public totalShares;      // 当前有效总持仓
    uint256 public carry;            // 无人持仓时收到的分红（挂账，首个持有人出现时入池）

    mapping(address => uint256) public share;      // 用户当前有效份额（惰性更新）
    mapping(address => uint256) public debt;       // 用户上次快照：份额 × accPerShare
    mapping(address => uint256) public pending;    // 已结算未领取
    mapping(address => uint256) public totalClaimed;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 m = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        minShare = m;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    /// 每笔税 = 一次分红存款（内盘买卖税 / 毕业后清算税 都走这里）
    function onTax(uint256) external payable override onlyToken {
        uint256 amt = msg.value;
        if (amt == 0) return;
        if (totalShares == 0) { carry += amt; return; }
        accPerShare += (carry + amt) * 1e18 / totalShares;
        carry = 0;
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken { _settle(buyer); }
    function onSell(address seller, uint256, uint256) external override onlyToken { _settle(seller); }
    function onGraduated(address, uint256) external override onlyToken {}
    function onTransfer(address from, address to, uint256) external onlyToken { _settle(from); _settle(to); }

    function _eligible(address who) internal view returns (bool) {
        if (who == address(0) || who == address(0xdEaD) || who == token || who == address(this)) return false;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("mainPair()"));
        address mp = (ok && ret.length >= 32) ? abi.decode(ret, (address)) : address(0);
        if (mp != address(0) && who == mp) return false;
        return true;
    }

    function _bal(address who) internal view returns (uint256 b) {
        if (!_eligible(who)) return 0;
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("balanceOf(address)", who));
        b = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 0;
        if (b < minShare) b = 0;
    }

    /// 结算累计收益（份额不变时也结算——claim 前必须先走这里）
    function _accrue(address who) internal {
        uint256 s = share[who];
        uint256 earned = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (earned > owed) pending[who] += earned - owed;
        debt[who] = earned;
    }

    function _settle(address who) internal {
        if (who == address(0)) return;
        uint256 bal = _bal(who);
        uint256 s = share[who];
        if (s == bal) { _accrue(who); return; }
        // ① 先结旧份额的累计收益
        _accrue(who);
        // ② 更新份额
        share[who] = bal;
        totalShares = totalShares - s + bal;
        // ③ 首个持有人出现 → 挂账分红直接记到其名下（此前无人持有，他全额承接）
        if (s == 0 && bal > 0 && carry > 0) {
            pending[who] += carry;
            carry = 0;
        }
        // ④ 债务快照（新份额从当前累计值起算）
        debt[who] = bal * accPerShare / 1e18;
    }

    function claimable(address who) public view returns (uint256) {
        // 精确值在 _settle 时落库；视图按「当前已记份额 × 累计 - 债务 + 未领」估算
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
