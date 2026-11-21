// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 大户配额：毕业税池按 50/30/20 发给买入金额前三名
contract WhaleCapMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public spent;
    address[3] public top;
    uint256 public pot;
    bool public paidOut;

    event Cap(address[3] winners, uint256[3] amounts);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid == 0) return;
        spent[buyer] += paid;
        _recalc(buyer);
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function _recalc(address who) internal {
        // 若 who 已在榜，先移除再重排
        address[4] memory cand = [who, top[0], top[1], top[2]];
        // 排序前四（按 spent 降序，去重）
        address[3] memory res;
        uint256 n = 0;
        for (uint256 i = 0; i < 4; i++) {
            address c = cand[i];
            if (c == address(0)) continue;
            bool dup = false;
            for (uint256 j = 0; j < n; j++) { if (res[j] == c) { dup = true; break; } }
            if (dup) continue;
            // 插入排序
            uint256 pos = n;
            while (pos > 0 && spent[c] > spent[res[pos - 1]]) { pos -= 1; }
            for (uint256 k = n; k > pos; k--) {
                if (k < 3) res[k] = res[k - 1];
            }
            if (pos < 3) res[pos] = c;
            if (n < 3) n += 1;
        }
        top[0] = res[0]; top[1] = res[1]; top[2] = res[2];
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 total = pot; pot = 0;
        uint256[3] memory amt;
        amt[0] = total / 2;
        amt[1] = total * 3 / 10;
        amt[2] = total - amt[0] - amt[1];
        for (uint256 i = 0; i < 3; i++) {
            if (top[i] != address(0)) {
                (bool ok,) = top[i].call{value: amt[i]}("");
                if (!ok) pot += amt[i];
            }
        }
        emit Cap(top, amt);
    }

    receive() external payable {}
}
