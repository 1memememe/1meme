// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 双彩虹：毕业时税池 60% 给最早 3 位买家（各 20%），40% 给最后 3 位买家均分
contract DoubleRainbowMod is IModule {
    address public token;
    bool public initialized;
    address[3] public early;
    address[3] public late;
    uint256 public joinedCount;
    uint256 public pot;
    bool public paidOut;

    event Rainbow(uint256 earlyEach, uint256 lateEach);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (joinedCount < 3) {
            for (uint256 i = 0; i < joinedCount; i++) { if (early[i] == buyer) return; }
            early[joinedCount] = buyer;
        }
        joinedCount += 1;
        // 维护"最近 3 位不同买家"：新买家放最前，保留旧榜上前 2 个不同买家
        address[3] memory fres;
        uint256 m = 1;
        fres[0] = buyer;
        for (uint256 i = 0; i < 3 && m < 3; i++) {
            address c = late[i];
            if (c == address(0) || c == buyer) continue;
            bool dup2 = false;
            for (uint256 j = 0; j < m; j++) { if (fres[j] == c) { dup2 = true; break; } }
            if (!dup2) { fres[m] = c; m += 1; }
        }
        late[0] = fres[0]; late[1] = fres[1]; late[2] = fres[2];
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 earlyTotal = pot * 6 / 10;
        uint256 lateTotal = pot - earlyTotal;
        pot = 0;
        uint256 eCount = 0;
        for (uint256 i = 0; i < 3; i++) { if (early[i] != address(0)) eCount += 1; }
        if (eCount > 0) {
            uint256 each = earlyTotal / eCount;
            for (uint256 i = 0; i < 3; i++) {
                if (early[i] != address(0)) {
                    (bool ok,) = early[i].call{value: each}("");
                    if (!ok) pot += each;
                }
            }
        } else pot += earlyTotal;
        uint256 lCount = 0;
        for (uint256 i = 0; i < 3; i++) { if (late[i] != address(0)) lCount += 1; }
        if (lCount > 0) {
            uint256 each = lateTotal / lCount;
            for (uint256 i = 0; i < 3; i++) {
                if (late[i] != address(0)) {
                    (bool ok,) = late[i].call{value: each}("");
                    if (!ok) pot += each;
                }
            }
        } else pot += lateTotal;
        emit Rainbow(earlyTotal, lateTotal);
    }

    receive() external payable {}
}
