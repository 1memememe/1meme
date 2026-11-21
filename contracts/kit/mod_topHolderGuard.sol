// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 持仓前三：毕业时按持仓量前三名分 50/30/20 税池
contract TopHolderGuardMod is IModule {
    address public token;
    bool public initialized;
    mapping(address => uint256) public weight;
    address[3] public top;
    uint256 public pot;
    bool public paidOut;

    event Top3(address[3] winners, uint256[3] amounts);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        weight[buyer] += tokensOut;
        _recalc(buyer);
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        weight[seller] = tokensIn > w ? 0 : w - tokensIn;
        _recalc(seller);
    }

    function _recalc(address who) internal {
        address[4] memory cand = [who, top[0], top[1], top[2]];
        address[3] memory res;
        uint256 n = 0;
        for (uint256 i = 0; i < 4; i++) {
            address c = cand[i];
            if (c == address(0)) continue;
            bool dup = false;
            for (uint256 j = 0; j < n; j++) { if (res[j] == c) { dup = true; break; } }
            if (dup) continue;
            uint256 pos = n;
            while (pos > 0 && weight[c] > weight[res[pos - 1]]) { pos -= 1; }
            for (uint256 k = n; k > pos; k--) { if (k < 3) res[k] = res[k - 1]; }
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
        emit Top3(top, amt);
    }

    receive() external payable {}
}
