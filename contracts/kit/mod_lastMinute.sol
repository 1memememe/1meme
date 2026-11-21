// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 最后冲刺：毕业前 X 秒内买入的人均分税池（记录每笔买入时间）
contract LastMinuteMod is IModule {
    address public token;
    bool public initialized;
    uint256 public window;
    address[] public recentBuyers;
    uint256[] public recentTimes;
    uint256 public pot;
    bool public paidOut;

    event Sprint(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 w = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        window = w == 0 ? 60 : w;   // 秒
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        recentBuyers.push(buyer);
        recentTimes.push(block.timestamp);
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 n = recentBuyers.length;
        if (n == 0) return;
        uint256 end = recentTimes[n - 1];
        uint256 count = 0;
        for (uint256 i = n; i > 0; i--) {
            if (recentTimes[i - 1] + window >= end) count += 1;
            else break;
        }
        if (count == 0) return;
        uint256 per = pot / count;
        pot = 0;
        for (uint256 i = n - count; i < n; i++) {
            (bool ok,) = recentBuyers[i].call{value: per}("");
            if (!ok) pot += per;
        }
        emit Sprint(per, count);
    }

    receive() external payable {}
}
