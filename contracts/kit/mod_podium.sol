// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 冠亚季军：毕业时税池按 50/30/20 发给最早买入的前三名买家
contract PodiumMod is IModule {
    address public token;
    bool public initialized;
    address[3] public podium;
    uint256 public joinedCount;
    uint256 public pot;
    bool public paidOut;

    event Podium(address[3] winners, uint256[3] amounts);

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
            // 不重复入选
            for (uint256 i = 0; i < joinedCount; i++) {
                if (podium[i] == buyer) return;
            }
            podium[joinedCount] = buyer;
            joinedCount += 1;
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 total = pot; pot = 0;
        uint256[3] memory shares = [uint256(total / 2), total * 3 / 10, total / 5];
        // 第一名 50%，第二名 30%，第三名 20%
        uint256[3] memory amounts = [shares[0], shares[1], total - shares[0] - shares[1]];
        for (uint256 i = 0; i < joinedCount; i++) {
            (bool ok,) = podium[i].call{value: amounts[i]}("");
            if (!ok) pot += amounts[i];
        }
        emit Podium(podium, amounts);
    }

    receive() external payable {}
}
