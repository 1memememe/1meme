// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 忠诚持有：从未卖过、且持有满 N 天的买家，毕业时均分税池
contract LoyalHolderMod is IModule {
    address public token;
    bool public initialized;
    uint256 public holdSeconds;
    mapping(address => uint256) public firstBuy;
    mapping(address => bool) public sold;
    address[] public members;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Loyal(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        holdSeconds = (d == 0 ? 7 : d) * 1 days;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (firstBuy[buyer] == 0) firstBuy[buyer] = block.timestamp;
        if (!joined[buyer] && members.length < 120) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address seller, uint256, uint256) external override onlyToken {
        sold[seller] = true;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut) return;
        paidOut = true;
        uint256 loyal = 0;
        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            if (!sold[m] && block.timestamp >= firstBuy[m] + holdSeconds) loyal += 1;
        }
        if (loyal == 0) return;
        uint256 per = pot / loyal;
        pot = 0;
        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            if (!sold[m] && block.timestamp >= firstBuy[m] + holdSeconds) {
                (bool ok,) = m.call{value: per}("");
                if (!ok) pot += per;
            }
        }
        emit Loyal(per, loyal);
    }

    receive() external payable {}
}
