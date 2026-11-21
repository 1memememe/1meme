// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 周挑战：每周（7 天）交易量第一名拿走当周税池，周期自动滚动
contract WeekChallengeMod is IModule {
    address public token;
    bool public initialized;
    uint256 public periodStart;
    mapping(address => uint256) public volume;
    uint256 public totalVolume;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    address public champion;

    event WeekWin(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        periodStart = block.timestamp;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        _roll();
        if (!joined[who]) { joined[who] = true; members.push(who); }
        volume[who] += amt;
        totalVolume += amt;
        if (champion == address(0) || volume[who] > volume[champion]) champion = who;
    }

    function _roll() internal {
        if (block.timestamp >= periodStart + 7 days) {
            if (champion != address(0) && pot > 0) {
                address w = champion;
                uint256 prize = pot; pot = 0;
                (bool ok,) = w.call{value: prize}("");
                if (!ok) pot = prize;
                emit WeekWin(w, prize);
            }
            // 重置周期：清空上一周期 volume（冠军与累计量都归零，公平下一周）
            for (uint256 i = 0; i < members.length; i++) { volume[members[i]] = 0; }
            totalVolume = 0;
            champion = address(0);
            members = new address[](0);
            periodStart = block.timestamp;
        }
    }

    function onGraduated(address, uint256) external override onlyToken {
        _roll();
    }

    receive() external payable {}
}
