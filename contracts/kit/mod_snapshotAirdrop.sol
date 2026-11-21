// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 快照空投：每满 X 笔买入拍一张持有人快照，毕业时按最后一张快照名单均分税池
contract SnapshotAirdropMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public counter;
    mapping(address => uint256) public weight;
    address[] public snapshot;
    uint256 public pot;
    bool public paidOut;

    event Snap(uint256 members, uint256 at);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = n == 0 ? 50 : n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        if (weight[buyer] == 0) snapshot.push(buyer);
        weight[buyer] += tokensOut;
        counter += 1;
        if (counter >= every) {
            counter = 0;
            // 清掉已卖光的（权重为 0）
            address[] memory clean = new address[](snapshot.length);
            uint256 m = 0;
            for (uint256 i = 0; i < snapshot.length; i++) {
                if (weight[snapshot[i]] > 0) { clean[m] = snapshot[i]; m += 1; }
            }
            delete snapshot;
            for (uint256 i = 0; i < m; i++) snapshot.push(clean[i]);
            emit Snap(m, block.number);
        }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        uint256 w = weight[seller];
        weight[seller] = tokensIn > w ? 0 : w - tokensIn;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || snapshot.length == 0) return;
        paidOut = true;
        uint256 per = pot / snapshot.length;
        pot = 0;
        for (uint256 i = 0; i < snapshot.length; i++) {
            (bool ok,) = snapshot[i].call{value: per}("");
            if (!ok) pot += per;
        }
    }

    receive() external payable {}
}
