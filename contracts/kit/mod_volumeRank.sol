// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 交易量排行·周期版：每 7 天结算一轮（毕业=第一轮），按当期交易量比例把税池记到各人账户，随时领取
contract VolumeRankMod is IModule {
    address public token;
    bool public initialized;
    uint256 public period;
    uint256 public periodStart;
    uint256 public round;

    mapping(address => uint256) public volume;    // 本周期累计交易量
    uint256 public pot;
    uint256 public totalVolume;
    mapping(address => uint256) public pending;   // 跨轮累计未领取
    mapping(address => uint256) public totalClaimed;
    address[] public members;

    event Claimed(address indexed who, uint256 amount);
    event RoundRolled(uint256 round, uint256 start);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        period = (d == 0 ? 7 : d) * 1 days;
        periodStart = block.timestamp;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _roll(); _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _roll(); _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        if (volume[who] == 0 && members.length < 250) members.push(who);   // 审计 C1 上限
        volume[who] += amt;
        totalVolume += amt;
    }

    /// 毕业 = 第一轮结算（A2）
    function onGraduated(address, uint256) external override onlyToken { _roll(); }

    function _roll() internal {
        if (block.timestamp < periodStart + period) return;
        // 按当期交易量比例把税池记到各人 pending（纯数学循环，无外部调用）
        if (totalVolume > 0 && pot > 0) {
            for (uint256 i = 0; i < members.length; i++) {
                address m = members[i];
                pending[m] += pot * volume[m] / totalVolume;
            }
        }
        // 清零本轮
        for (uint256 i = 0; i < members.length; i++) volume[members[i]] = 0;
        members = new address[](0);
        totalVolume = 0;
        pot = 0;
        round += 1;
        periodStart = block.timestamp;
        emit RoundRolled(round, periodStart);
    }

    function claim() external {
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
